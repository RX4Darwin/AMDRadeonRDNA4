// RDNA4Mesh.hpp: Metal's mesh pipelines (MTLMeshRenderPipelineDescriptor, drawMesh...), part of RDNA4MTLDevice.mm, which includes it.
//
// Made of what the driver has already, not the card's mesh pipeline: the mesh function runs as a compute kernel that writes each
// threadgroup's vertices, primitives and indices into a record of the arena, and an ordinary draw of a vertex function made by the
// translator reads them (src/gpubundle/helpers/air2amdgpu/mesh.hpp has the records). Both are recorded steps of the render pass's command buffer, in order;
// the device puts its barrier between a dispatch and a draw either way round, so each draw reads finished records and the next piece may
// write over them. The primitives come in the order of their threadgroups, as Metal has them.
//
// A grid whose records do not fit the arena is run in pieces: dispatch, draw, dispatch, draw. An object function is a kernel too, before
// them; how many mesh threadgroups it asked for is then counted by the card (rdna4.metal, rdna4_mesh_*), and the pieces are indirect ones,
// as many as the most it may ask for could need, kMeshPieces of them at most. The CPU waits for none of it.

enum {
	kMeshPieces = 32,              // indirect pieces recorded for a grid known only when it runs
	kMeshDirectPieces = 4096,      // pieces of a grid known when it is encoded
	kMeshObjects = 16384,          // object threadgroups a piece
	kMeshThreads = 1024,           // threads a threadgroup, as a kernel's
	kMeshPayload = 16384,          // bytes of a payload (Metal's limit)
	kMeshGridDefault = 1024,       // mesh threadgroups an object may ask for where neither function nor descriptor says (Metal's limit)
	kMeshGridMost = 1 << 20,
};

// What the translator says of a mesh or object function (RDNA4_MTLC_MESH)
struct RDNA4MeshNote { uint32_t magic, info, vertices, primitives, corners, stride, payload, maxGroups, maxThreads; };
static_assert(sizeof(RDNA4MeshNote) == 4 * RDNA4_MTLC_MESH_WORDS, "RDNA4_MTLC_MESH's layout");

// What the kernels that count on the card are given (rdna4.metal, rdna4_mesh_count)
struct RDNA4MeshCount {
	RDNA4MeshInfo info;
	uint64_t refused;
	uint32_t objects, indirect, pieces, piece, most, vertices, objectSize[3];
	uint32_t infosAt, dispatchAt, drawAt, objectAt, gridsAt;
};
static_assert(sizeof(RDNA4MeshCount) == 136, "rdna4_mesh_count's layout");

@implementation RDNA4MTLComputePipeline (Mesh)
- (BOOL)meshNote:(RDNA4MeshNote *)note
{
	const NSUInteger after = sizeof *note + 8;   // (the written mask's record is last)
	if (_elf.length < after)
		return NO;
	memcpy(note, (const uint8_t *)_elf.bytes + _elf.length - after, sizeof *note);
	return note->magic == RDNA4_MTLC_MESH && note->info < kTableBuffers;
}
@end

// The mesh function under the name by which the translator makes the vertex function that draws its records.
@interface RDNA4MeshVertexFunction : NSObject <MTLFunction>
@end
@implementation RDNA4MeshVertexFunction {
	id<MTLFunction> _mesh;
}
@synthesize label;
- (instancetype)initWithFunction:(id<MTLFunction>)mesh
{
	if ((self = [super init]))
		_mesh = mesh;
	return self;
}
- (id<MTLDevice>)device { return _mesh.device; }
- (NSString *)name { return [_mesh.name stringByAppendingString:@":mesh-vertex"]; }
- (MTLFunctionType)functionType { return MTLFunctionTypeVertex; }
- (NSData *)bitcodeData { return functionAir(_mesh, nil); }
RDNA4_ANSWER_MISSING
@end

@interface RDNA4MTLMeshPipeline : RDNA4MTLRenderPipeline   // the draw's pipeline, with the kernels before it
- (instancetype)initWithDevice:(RDNA4MTLDevice *)device meshDescriptor:(MTLMeshRenderPipelineDescriptor *)d error:(NSError **)error;
@property (readonly) RDNA4MTLComputePipeline *mesh, *object;   // object: nil without an object function
@property (readonly) RDNA4MeshNote meshNote, objectNote;
@property (readonly) uint32_t payloadStride;
@property (readonly) BOOL rasterizes;
@end

@implementation RDNA4MTLMeshPipeline {
	NSUInteger _maxGroups, _maxObjectThreads, _maxMeshThreads;
}

- (instancetype)initWithDevice:(RDNA4MTLDevice *)device meshDescriptor:(MTLMeshRenderPipelineDescriptor *)d error:(NSError **)error
{
	NSError *why = nil;
	auto refuse = [&](NSString *what) { why = rdna4Error([NSString stringWithFormat:@"mesh pipeline %@: %@", d.label ?: d.meshFunction.name, what], 0); };
	id<MTLFunction> mesh = d.meshFunction, object = d.objectFunction;
	MTLRenderPipelineDescriptor *r = [MTLRenderPipelineDescriptor new];
	RDNA4MTLComputePipeline *kernel = nil, *objects = nil;
	RDNA4MeshNote note = {}, objectNote = {};
	NSUInteger payload = d.payloadMemoryLength;
	MTLLinkedFunctions *meshLinked = nil, *objectLinked = nil, *fragmentLinked = nil;
	BOOL commandBuffers = NO;
	if (@available(macOS 14.0, *)) {
		meshLinked = d.meshLinkedFunctions, objectLinked = d.objectLinkedFunctions, fragmentLinked = d.fragmentLinkedFunctions;
		commandBuffers = d.supportIndirectCommandBuffers;
	}

	if (!mesh || mesh.device != device || (object && object.device != device))
		refuse(@"it needs a mesh function, and its functions made by this device");
	if (!why && (kernel = [[RDNA4MTLComputePipeline alloc] initWithDevice:device function:mesh linked:meshLinked.privateFunctions error:&why]) &&
	    (![kernel meshNote:&note] || !note.stride || note.corners < 1 || !note.primitives || note.stride > kMeshArena))
		refuse(@"its mesh function is none");
	if (!why && object && (objects = [[RDNA4MTLComputePipeline alloc] initWithDevice:device function:object linked:objectLinked.privateFunctions error:&why]) &&
	    (![objects meshNote:&objectNote] || objectNote.stride))
		refuse(@"its object function is none");
	if (!why && note.payload && !object)
		refuse(@"its mesh function reads a payload, and there is no object function");
	payload = MAX(payload, (NSUInteger)MAX(note.payload, objectNote.payload));
	const NSUInteger groups = d.maxTotalThreadgroupsPerMeshGrid ?: objectNote.maxGroups ?: (NSUInteger)kMeshGridDefault;
	if (!why && payload > kMeshPayload)
		refuse([NSString stringWithFormat:@"a payload of %lu bytes: %d at most", (unsigned long)payload, kMeshPayload]);
	if (!why && groups > kMeshGridMost)
		refuse([NSString stringWithFormat:@"%lu threadgroups a mesh grid: %d at most", (unsigned long)groups, kMeshGridMost]);
	const NSUInteger meshThreads = d.maxTotalThreadsPerMeshThreadgroup ?: note.maxThreads ?: (NSUInteger)kMeshThreads;
	const NSUInteger objectThreads = d.maxTotalThreadsPerObjectThreadgroup ?: objectNote.maxThreads ?: (NSUInteger)kMeshThreads;
	if (!why && (meshThreads > kMeshThreads || objectThreads > kMeshThreads))
		refuse([NSString stringWithFormat:@"%lu threads a threadgroup: %d at most", (unsigned long)MAX(meshThreads, objectThreads), kMeshThreads]);
	if (!why) {
		// an ordinary pipeline's descriptor for the draw; translated here first, as RDNA4MTLRenderPipeline draws nothing with a function it
		// cannot translate where a mesh pipeline should be refused
		uint32_t unused;
		NSData *blob = nil;
		if (d.label)   // (nil is asserted against)
			r.label = d.label;
		r.vertexFunction = [[RDNA4MeshVertexFunction alloc] initWithFunction:mesh];
		r.fragmentFunction = d.fragmentFunction;
		if (meshLinked)
			r.vertexLinkedFunctions = meshLinked;
		if (fragmentLinked)
			r.fragmentLinkedFunctions = fragmentLinked;
		r.rasterSampleCount = d.rasterSampleCount;
		r.supportIndirectCommandBuffers = commandBuffers;
		r.maxVertexAmplificationCount = d.maxVertexAmplificationCount;
		r.alphaToCoverageEnabled = d.alphaToCoverageEnabled;
		r.alphaToOneEnabled = d.alphaToOneEnabled;
		for (NSUInteger i = 0; i < 8; i++)
			r.colorAttachments[i] = d.colorAttachments[i];
		r.depthAttachmentPixelFormat = d.depthAttachmentPixelFormat;
		r.stencilAttachmentPixelFormat = d.stencilAttachmentPixelFormat;
		why = translateFunction(r.vertexFunction, meshLinked.privateFunctions, nil, &blob, &unused);
		if (!why && r.fragmentFunction)
			why = translateFunction(r.fragmentFunction, fragmentLinked.privateFunctions, nil, &blob, &unused);
	}
	if (!why && (self = [super initWithDevice:device descriptor:r error:&why]) && self.broken)
		refuse(@"its draw's shaders do not fit");
	if (why) {
		if (error)
			*error = why;
		return nil;
	}
	_mesh = kernel, _object = objects, _meshNote = note, _objectNote = objectNote;
	_payloadStride = ((uint32_t)MAX(payload, (NSUInteger)1) + 15) & ~15u;
	_rasterizes = d.rasterizationEnabled;
	_maxGroups = groups, _maxMeshThreads = meshThreads, _maxObjectThreads = objectThreads;
	return self;
}

- (NSUInteger)maxTotalThreadgroupsPerMeshGrid { return _maxGroups; }
- (NSUInteger)maxTotalThreadsPerMeshThreadgroup { return _maxMeshThreads; }
- (NSUInteger)maxTotalThreadsPerObjectThreadgroup { return _object ? _maxObjectThreads : 0; }
- (NSUInteger)meshThreadExecutionWidth { return 32; }
- (NSUInteger)objectThreadExecutionWidth { return _object ? 32 : 0; }
- (MTLSize)requiredThreadsPerMeshThreadgroup { return MTLSizeMake(0, 0, 0); }
- (MTLSize)requiredThreadsPerObjectThreadgroup { return MTLSizeMake(0, 0, 0); }
@end

@implementation RDNA4MTLDevice (Mesh)
- (id<MTLRenderPipelineState>)newRenderPipelineStateWithMeshDescriptor:(MTLMeshRenderPipelineDescriptor *)descriptor options:(MTLPipelineOption)options
                                                            reflection:(MTLAutoreleasedRenderPipelineReflection *)reflection error:(NSError **)error
{
	if (error)
		*error = nil;
	RDNA4MTLMeshPipeline *state = [[RDNA4MTLMeshPipeline alloc] initWithDevice:self meshDescriptor:descriptor error:error];
	if (reflection) {   // ponytail: the fragment function's arguments only (the kernels' translations do not list theirs)
		RDNA4RenderReflection *own = state ? [RDNA4RenderReflection new] : nil;
		own.fragmentArguments = reflectedArguments([state argumentsOf:1], nil);
		*reflection = (id)own;
	}
	return state;
}

- (void)newRenderPipelineStateWithMeshDescriptor:(MTLMeshRenderPipelineDescriptor *)descriptor options:(MTLPipelineOption)options
                               completionHandler:(MTLNewRenderPipelineStateWithReflectionCompletionHandler)handler
{
	MTLMeshRenderPipelineDescriptor *d = [descriptor copy];   // (the caller may change its own meanwhile)
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		NSError *error = nil;
		MTLAutoreleasedRenderPipelineReflection reflection = nil;
		id<MTLRenderPipelineState> state = [self newRenderPipelineStateWithMeshDescriptor:d options:options reflection:&reflection error:&error];
		handler(state, reflection, error);
	});
}
@end

// Memory of the card's for records or payloads, kept by the command buffers that use it and then for the next ones.
@interface RDNA4MeshArena : NSObject
@property (readonly) RDNA4MTLBuffer *buffer;
@end
@implementation RDNA4MeshArena
static os_unfair_lock gMeshArenaLock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<RDNA4MTLBuffer *> *gMeshArenas;   // (gMeshArenaLock) unused ones

+ (instancetype)arenaFor:(RDNA4MTLDevice *)device bytes:(NSUInteger)bytes
{
	RDNA4MeshArena *a = [self new];
	os_unfair_lock_lock(&gMeshArenaLock);
	for (NSUInteger i = 0; i < gMeshArenas.count && !a->_buffer; i++)
		if (gMeshArenas[i].device == device && gMeshArenas[i].length >= bytes) {
			a->_buffer = gMeshArenas[i];
			[gMeshArenas removeObjectAtIndex:i];
		}
	os_unfair_lock_unlock(&gMeshArenaLock);
	NSUInteger size = 1 << 20;
	while (size < bytes)
		size *= 2;
	a->_buffer = a->_buffer ?: [[RDNA4MTLBuffer alloc] initWithDevice:device length:size options:MTLResourceStorageModePrivate zeroed:NO];
	return a->_buffer.gpuAddress ? a : nil;
}

- (void)dealloc
{
	if (!_buffer)
		return;
	os_unfair_lock_lock(&gMeshArenaLock);
	gMeshArenas = gMeshArenas ?: [NSMutableArray array];
	if (gMeshArenas.count < 8)
		[gMeshArenas addObject:_buffer];
	os_unfair_lock_unlock(&gMeshArenaLock);
}
@end

@implementation RDNA4MTLComputeEncoder (Mesh)
// `count` threadgroups in a row (nil `indirect`), or as many as the counts at `offset` in it say, of a mesh or object function's kernel,
// with the info at `at` in `info` bound where the translator left room; what the app bound there is back afterwards. NO: no memory for it.
- (BOOL)mesh:(RDNA4MTLComputePipeline *)pipeline note:(const RDNA4MeshNote &)note info:(id<MTLBuffer>)info at:(NSUInteger)at bytes:(const RDNA4MeshInfo *)bytes
       count:(NSUInteger)count indirect:(id<MTLBuffer>)indirect offset:(NSUInteger)offset size:(MTLSize)size
{
	const uint64_t address = _addresses[note.info];
	__unsafe_unretained id<MTLBuffer> bound = _bound[note.info];
	[self setComputePipelineState:pipeline];
	if (info)
		[self setBuffer:info offset:at atIndex:note.info];
	else
		[self setBytes:bytes length:sizeof *bytes atIndex:note.info];
	const BOOL there = _bound[note.info] && _addresses[note.info] > at;   // (an address of 0 would send the kernel's writes there)
	if (there && indirect) {
		_ownGrid = YES;
		[self dispatchThreadgroupsWithIndirectBuffer:indirect indirectBufferOffset:offset threadsPerThreadgroup:size];
		_ownGrid = NO;
	} else if (there)
		[self dispatchThreadgroups:MTLSizeMake(count, 1, 1) threadsPerThreadgroup:size];
	_addresses[note.info] = address, _bound[note.info] = bound;
	return there;
}
@end

// A render encoder's mesh and object stages: their bindings, as compute encoders of its command buffer, and the arena its draws share.
@interface RDNA4MeshStages : NSObject {
@public
	RDNA4MTLComputeEncoder *mesh, *object, *count;   // count: the driver's own kernels
	RDNA4MeshArena *records, *payloads, *table;
}
@end
@implementation RDNA4MeshStages
@end

@implementation RDNA4MTLRenderEncoder (Mesh)
- (RDNA4MeshStages *)meshStages
{
	if (!_mesh) {
		_mesh = [RDNA4MeshStages new];
		_mesh->mesh = [[RDNA4MTLComputeEncoder alloc] initWithCommandBuffer:_commandBuffer];
		_mesh->object = [[RDNA4MTLComputeEncoder alloc] initWithCommandBuffer:_commandBuffer];
		_mesh->count = [[RDNA4MTLComputeEncoder alloc] initWithCommandBuffer:_commandBuffer];
	}
	return _mesh;
}

- (RDNA4MeshStages *)meshStagesFor:(RDNA4MTLCommandBuffer *)commandBuffer
{
	RDNA4MeshStages *now = [self meshStages], *made = [RDNA4MeshStages new];
	made->mesh = [now->mesh copyFor:commandBuffer], made->object = [now->object copyFor:commandBuffer], made->count = [now->count copyFor:commandBuffer];
	made->records = now->records, made->payloads = now->payloads, made->table = now->table;
	return made;
}

// A command's mesh draw, with the buffers it sets or the encoder's, which has its own back afterwards
- (void)meshCommand:(const IndirectCommand &)c inherits:(BOOL)inherits
{
	RDNA4MeshStages *was = [self meshStages], *own = [self meshStagesFor:_commandBuffer];
	if (!inherits)
		[own->mesh unbindBuffers], [own->object unbindBuffers];
	[own->mesh bindCommand:c.buffers[0]];
	[own->object bindCommand:c.buffers[2]];
	for (const auto &m : c.groupMemory)
		[own->object setThreadgroupMemoryLength:m.second atIndex:m.first];
	_mesh = own;
	if (c.kind == IndirectCommand::MeshThreads)
		[self drawMeshThreads:c.grid threadsPerObjectThreadgroup:c.objectGroup threadsPerMeshThreadgroup:c.group];
	else
		[self drawMeshThreadgroups:c.grid threadsPerObjectThreadgroup:c.objectGroup threadsPerMeshThreadgroup:c.group];
	was->records = own->records, was->payloads = own->payloads, was->table = own->table;
	_mesh = was;
}

- (void)meshFails:(NSString *)what
{
	NSError *why = rdna4Error(what, 0);
	[_commandBuffer recordDraw:^NSError * { return why; }];
}

// The records' draw, those of a view's: vertex buffer 0 the arena, what the app bound there back afterwards.
- (void)meshDraw:(const RDNA4MeshNote &)note view:(uint32_t)view count:(NSUInteger)groups indirect:(id<MTLBuffer>)indirect offset:(NSUInteger)offset
{
	const uint64_t address = _addresses[0][0];
	__unsafe_unretained id<MTLBuffer> bound = _bound[0][0];
	const MTLPrimitiveType type = note.corners == 3 ? MTLPrimitiveTypeTriangle : note.corners == 2 ? MTLPrimitiveTypeLine : MTLPrimitiveTypePoint;
	[self bind:0 buffer:_mesh->records.buffer offset:0 index:0];
	_view = view + 1;
	if (indirect)
		[self drawPrimitives:type indirectBuffer:indirect indirectBufferOffset:offset];
	else
		[self drawPrimitives:type vertexStart:0 vertexCount:groups * note.primitives * note.corners instanceCount:1 baseInstance:0];
	_view = 0;
	_addresses[0][0] = address, _bound[0][0] = bound;
}

// `grid` threadgroups (of the object function if there is one), `threads` the object grid's threads; or, with `indirect`, the grid there.
- (void)mesh:(MTLSize)grid threads:(MTLSize)threads indirect:(id<MTLBuffer>)indirect offset:(NSUInteger)indirectOffset
  objectSize:(MTLSize)objectSize meshSize:(MTLSize)meshSize
{
	@autoreleasepool {
		RDNA4MTLMeshPipeline *p = [(id)_pipeline isKindOfClass:[RDNA4MTLMeshPipeline class]] ? (RDNA4MTLMeshPipeline *)_pipeline : nil;
		if (!p)
			return [self meshFails:@"a mesh draw without a mesh pipeline"];
		RDNA4MTLDevice *device = (RDNA4MTLDevice *)self.device;
		__unsafe_unretained RDNA4MTLCommandBuffer *cb = _commandBuffer;   // (the steps are its own)
		RDNA4MeshStages *stages = [self meshStages];
		const RDNA4MeshNote note = p.meshNote, objectNote = p.objectNote;
		const BOOL objects = p.object != nil, draws = p.rasterizes;
		auto fits = [](MTLSize s, NSUInteger most) {
			return s.width && s.height && s.depth && s.width <= most && s.height <= most && s.depth <= most && s.width * s.height * s.depth <= most;
		};
		if (!fits(meshSize, p.maxTotalThreadsPerMeshThreadgroup) || (objects && !fits(objectSize, p.maxTotalThreadsPerObjectThreadgroup)))
			return [self meshFails:@"a mesh draw with more threads a threadgroup than its pipeline has, or none"];
		if (indirect && ![(id)indirect isKindOfClass:[RDNA4MTLBuffer class]])
			return [self meshFails:@"an indirect mesh draw's arguments in a buffer of another device"];
		uint32_t g[3] = { (uint32_t)grid.width, (uint32_t)grid.height, (uint32_t)grid.depth };
		if (grid.width > UINT32_MAX || grid.height > UINT32_MAX || grid.depth > UINT32_MAX)
			return [self meshFails:@"a mesh draw's grid past 32 bits"];
		const uint64_t total = indirect ? 0 : meshProduct(g);
		if (!indirect && !total)
			return;
		// The mesh threadgroups of a piece: their records in the arena, their vertices in one draw.
		const uint64_t piece = meshPiece(note.stride, note.primitives * note.corners);
		auto grown = [&](RDNA4MeshArena *__strong &arena, uint64_t bytes) -> BOOL {   // one the encoder's draws share, large enough for this
			if (arena.buffer.length < bytes)
				arena = [RDNA4MeshArena arenaFor:device bytes:bytes];
			[cb hold:arena];
			return arena != nil;
		};
		auto room = [&](uint64_t groups) { return grown(stages->records, MIN(groups, piece) * note.stride); };
		RDNA4MeshInfo info = {};
		info.payloadStride = p.payloadStride, info.views = [self views];

		if (!objects && !indirect) {
			if (total > (uint64_t)kMeshDirectPieces * piece)
				return [self meshFails:[NSString stringWithFormat:@"a mesh draw of %llu threadgroups: %llu at most", total, (uint64_t)kMeshDirectPieces * piece]];
			if (!room(total))
				return [self meshFails:@"no memory for a mesh draw's records"];
			info.records = stages->records.buffer.gpuAddress;
			memcpy(info.groups, g, sizeof g);
			for (uint64_t first = 0; first < total; first += piece) {
				const uint64_t n = MIN(total - first, piece);
				info.first = (uint32_t)first;
				for (info.view = 0; info.view < info.views; info.view++) {
					if (![stages->mesh mesh:p.mesh note:note info:nil at:0 bytes:&info count:n indirect:nil offset:0 size:meshSize])
						return [self meshFails:@"no memory for a mesh draw's arguments"];
					if (draws)
						[self meshDraw:note view:info.view count:n indirect:nil offset:0];
				}
			}
			return;
		}

		// The counts are known when it runs. The object threadgroups in pieces of their own (one for an indirect grid), the table filled anew
		// for each: the object kernel's info, the mesh pieces', their indirect arguments, then a grid and its first threadgroup's number for
		// each object.
		if (indirect && (indirectOffset % 4 || indirectOffset + 12 > indirect.length))
			return [self meshFails:@"an indirect mesh draw's arguments outside its buffer"];
		const uint64_t most = p.maxTotalThreadgroupsPerMeshGrid;
		const uint64_t objectPiece = !objects ? 1 : MIN((uint64_t)kMeshObjects, kMeshArena / info.payloadStride);
		const uint64_t objectTotal = !objects ? 1 : indirect ? objectPiece : total;
		if (objectTotal > 64 * objectPiece)
			return [self meshFails:[NSString stringWithFormat:@"a mesh draw of %llu object threadgroups: %llu at most", objectTotal, 64 * objectPiece]];
		const uint64_t together = MIN(objectTotal, objectPiece);   // objects a table
		const uint32_t pieces = !objects ? kMeshPieces : (uint32_t)MIN((uint64_t)kMeshPieces, (together * most + piece - 1) / piece);
		RDNA4MeshCount count = {};
		count.infosAt = sizeof info, count.dispatchAt = (count.infosAt + info.views * pieces * sizeof info + 15) & ~15u,
		count.drawAt = count.dispatchAt + 16 * pieces;
		count.objectAt = count.drawAt + 16 * pieces, count.gridsAt = (count.objectAt + 16 + 255) & ~255u;
		count.refused = [cb refusedCounts];
		if (!room(objects ? together * most : piece) || (objects && !grown(stages->payloads, together * info.payloadStride)) ||
		    !grown(stages->table, count.gridsAt + 16 * together) || !count.refused)
			return [self meshFails:@"no memory for a mesh draw's records"];
		id<MTLComputePipelineState> shape = tilePipeline(device, @"rdna4_mesh_grid"), number = tilePipeline(device, @"rdna4_mesh_number");
		if (!shape || !number)
			return [self meshFails:@"a mesh draw without the driver's kernels"];
		RDNA4MTLBuffer *table = stages->table.buffer;
		info.records = stages->records.buffer.gpuAddress, info.payloads = stages->payloads.buffer.gpuAddress, info.table = table.gpuAddress + count.gridsAt;
		memcpy(info.groups, g, sizeof g);
		info.threads[0] = (uint32_t)threads.width, info.threads[1] = (uint32_t)threads.height, info.threads[2] = (uint32_t)threads.depth;
		count.indirect = indirect != nil, count.pieces = pieces, count.piece = (uint32_t)piece, count.most = (uint32_t)most;
		count.vertices = note.primitives * note.corners;
		if (objects)
			count.objectSize[0] = (uint32_t)objectSize.width, count.objectSize[1] = (uint32_t)objectSize.height, count.objectSize[2] = (uint32_t)objectSize.depth;
		RDNA4MTLComputeEncoder *counter = stages->count;
		[counter setBuffer:table offset:0 atIndex:2];
		for (uint64_t start = 0; start < objectTotal; start += objectPiece) {
			count.objects = (uint32_t)MIN(objectTotal - start, objectPiece);
			info.first = (uint32_t)start;
			count.info = info;
			[counter setBytes:&count length:sizeof count atIndex:1];
			if (indirect) {
				[counter setComputePipelineState:shape];
				[counter setBuffer:indirect offset:indirectOffset atIndex:0];
				[counter dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
			}
			if (objects && ![stages->object mesh:p.object note:objectNote info:indirect ? table : nil at:0 bytes:&info count:count.objects
			                            indirect:indirect ? table : nil offset:count.objectAt size:objectSize])
				return [self meshFails:@"no memory for a mesh draw's arguments"];
			[counter setComputePipelineState:number];
			[counter setThreadgroupMemoryLength:32 * 4 atIndex:0];
			[counter dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1024, 1, 1)];
			for (uint32_t i = 0; i < pieces * info.views; i++) {   // (a piece's views one after the other, in the same arena)
				const uint32_t k = i / info.views, view = i % info.views;
				if (![stages->mesh mesh:p.mesh note:note info:table at:count.infosAt + (view * pieces + k) * sizeof info bytes:NULL count:0 indirect:table
				                offset:count.dispatchAt + 16 * k size:meshSize])
					return [self meshFails:@"no memory for a mesh draw's arguments"];
				if (draws)
					[self meshDraw:note view:view count:0 indirect:table offset:count.drawAt + 16 * k];
			}
		}
	}
}

- (void)drawMeshThreadgroups:(MTLSize)grid threadsPerObjectThreadgroup:(MTLSize)objectSize threadsPerMeshThreadgroup:(MTLSize)meshSize
{
	[self mesh:grid threads:MTLSizeMake(grid.width * objectSize.width, grid.height * objectSize.height, grid.depth * objectSize.depth)
	  indirect:nil offset:0 objectSize:objectSize meshSize:meshSize];
}

- (void)drawMeshThreads:(MTLSize)threads threadsPerObjectThreadgroup:(MTLSize)objectSize threadsPerMeshThreadgroup:(MTLSize)meshSize
{
	// a mesh grid is rounded down to whole threadgroups, an object grid's last ones may be partial (as Metal's header has it)
	const BOOL objects = [(id)_pipeline isKindOfClass:[RDNA4MTLMeshPipeline class]] && ((RDNA4MTLMeshPipeline *)_pipeline).object;
	const MTLSize s = objects ? objectSize : meshSize;
	auto groups = [&](NSUInteger n, NSUInteger size) { return !size ? 0 : objects ? (n + size - 1) / size : n / size; };
	[self mesh:MTLSizeMake(groups(threads.width, s.width), groups(threads.height, s.height), groups(threads.depth, s.depth)) threads:threads
	  indirect:nil offset:0 objectSize:objectSize meshSize:meshSize];
}

- (void)drawMeshThreadgroupsWithIndirectBuffer:(id<MTLBuffer>)indirect indirectBufferOffset:(NSUInteger)offset
                   threadsPerObjectThreadgroup:(MTLSize)objectSize threadsPerMeshThreadgroup:(MTLSize)meshSize
{
	if (indirect)
		[self mesh:MTLSizeMake(1, 1, 1) threads:objectSize indirect:indirect offset:offset objectSize:objectSize meshSize:meshSize];
}

// The two stages' bindings, as a compute encoder's (textures and samplers 0-15).
#define RDNA4_MESH_STAGE(Stage, stage)                                                                                                     \
	-(void)set##Stage##Bytes : (const void *)b length : (NSUInteger)n atIndex : (NSUInteger)i                                           \
	{                                                                                                                                  \
		[[self meshStages]->stage setBytes:b length:n atIndex:i];                                                                      \
	}                                                                                                                                  \
	-(void)set##Stage##Buffer : (id<MTLBuffer>)b offset : (NSUInteger)o atIndex : (NSUInteger)i                                         \
	{                                                                                                                                  \
		[[self meshStages]->stage setBuffer:b offset:o atIndex:i];                                                                     \
	}                                                                                                                                  \
	-(void)set##Stage##BufferOffset : (NSUInteger)o atIndex : (NSUInteger)i                                                             \
	{                                                                                                                                  \
		[[self meshStages]->stage setBufferOffset:o atIndex:i];                                                                        \
	}                                                                                                                                  \
	-(void)set##Stage##Buffers : (const id<MTLBuffer> __unsafe_unretained[])b offsets : (const NSUInteger[])o withRange : (NSRange)r    \
	{                                                                                                                                  \
		[[self meshStages]->stage setBuffers:b offsets:o withRange:r];                                                                 \
	}                                                                                                                                  \
	-(void)set##Stage##Texture : (id<MTLTexture>)t atIndex : (NSUInteger)i                                                              \
	{                                                                                                                                  \
		[[self meshStages]->stage setTexture:t atIndex:i];                                                                             \
	}                                                                                                                                  \
	-(void)set##Stage##Textures : (const id<MTLTexture> __unsafe_unretained[])t withRange : (NSRange)r                                  \
	{                                                                                                                                  \
		[[self meshStages]->stage setTextures:t withRange:r];                                                                          \
	}                                                                                                                                  \
	-(void)set##Stage##SamplerState : (id<MTLSamplerState>)s atIndex : (NSUInteger)i                                                    \
	{                                                                                                                                  \
		[[self meshStages]->stage setSamplerState:s atIndex:i];                                                                        \
	}                                                                                                                                  \
	-(void)set##Stage##SamplerStates : (const id<MTLSamplerState> __unsafe_unretained[])s withRange : (NSRange)r                        \
	{                                                                                                                                  \
		[[self meshStages]->stage setSamplerStates:s withRange:r];                                                                     \
	}                                                                                                                                  \
	-(void)set##Stage##SamplerState : (id<MTLSamplerState>)s lodMinClamp : (float)lo lodMaxClamp : (float)hi atIndex : (NSUInteger)i    \
	{                                                                                                                                  \
		[[self meshStages]->stage setSamplerState:s atIndex:i]; /* (the sampler's own clamps, as the vertex stage's) */               \
	}
RDNA4_MESH_STAGE(Mesh, mesh)
RDNA4_MESH_STAGE(Object, object)
#undef RDNA4_MESH_STAGE
- (void)setObjectThreadgroupMemoryLength:(NSUInteger)length atIndex:(NSUInteger)i { [[self meshStages]->object setThreadgroupMemoryLength:length atIndex:i]; }
@end
