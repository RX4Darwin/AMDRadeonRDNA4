// mesh.hpp: Metal's mesh and object functions (!air.mesh, !air.object) for air2amdgpu.cpp, which includes it.
//
// Neither runs on the hardware's mesh pipeline. A mesh function becomes a compute kernel that writes what its threadgroup makes into a
// record of its own in memory, and a vertex function made here (asked for as the mesh function's name + kMeshVertex) draws the records:
// vertex id = (record * NP + primitive) * K + corner for a mesh of up to NV vertices and NP primitives of K corners, so the primitives
// come in the order of their threadgroups and indices. An object function becomes a kernel too: its payload and its mesh grid in memory.
//
// A record: u32 primitives; at +16 NV + 1 vertices (the position, then each member as 32-bit words), NP + 1 primitives' values, then
// K * NP indices of a byte each. The one vertex, primitive and index too many take what the function writes past its own maximum: every
// store lands in the record, whatever the function computes. The vertex function clamps what it reads the same way.
//
// The kernels get what their arguments cannot say in one more constant buffer at the first index the function leaves free (Info; the
// host learns the index from the MeshNote after the code object), and are dispatched as a row of threadgroups:
struct MeshInfo {   // as RDNA4MeshInfo in src/gpubundle/driver/RDNA4Mesh.hpp
	enum { Records = 0, Payloads = 8, Table = 16, First = 24, Objects = 28, Groups = 32, Search = 44, Threads = 48, PayloadStride = 60, View = 64, Views = 68 };
};
static const char kMeshVertex[] = ":mesh-vertex";

struct MeshMember { uint32_t at; unsigned words; bool real; std::string name; };   // real: floats
struct MeshLayout {
	unsigned nv = 0, np = 0, corners = 0;
	uint32_t vertexBytes = 16, primitiveBytes = 0, vertices = 16, primitives = 0, indices = 0, stride = 0;
	std::map<int64_t, MeshMember> vertexData, primitiveData;   // by the member number the function's calls give
	int layer = -1, viewport = -1, id = -1, culled = -1;   // in a primitive's values
	int clip = -1;                // in a vertex's: its clip distances
	unsigned clips = 0;
};

// A member's type by its Metal name ("float3", "uint", "half4"): its 32-bit words, and whether they are floats; 0 words: none known here.
static unsigned meshWords(StringRef type, bool &real) {
	unsigned words = 1;
	if (!type.empty() && type.back() >= '2' && type.back() <= '4') {
		words = static_cast<unsigned>(type.back() - '0');
		type = type.drop_back();
	}
	real = type == "float" || type == "half";
	static const char *const kinds[] = {"int", "uint", "short", "ushort", "char", "uchar", "bool"};
	return real || is_contained(kinds, type) ? words : 0;
}

static std::string mdAfter(const MDNode *n, StringRef key) {
	for (unsigned k = 0; k + 1 < n->getNumOperands(); k++)
		if (mdString(n, k) == key)
			return mdString(n, k + 1);
	return "";
}

static std::string meshLayout(const MDNode *inputs, MeshLayout &l) {
	const MDNode *info = nullptr;
	for (const MDOperand &op : inputs->operands())
		if (const auto *a = cast<MDNode>(op); mdString(a, 1) == "air.mesh")
			info = dyn_cast<MDNode>(a->getOperand(2));
	if (!info || info->getNumOperands() < 6 || mdString(info, 0) != "air.mesh_type_info")
		return "the mesh function's output is not as expected";
	const int64_t nv = mdInt(info, 3), np = mdInt(info, 4);
	const std::string topology = mdString(info, 5);
	l.corners = topology == "air.triangle" ? 3 : topology == "air.line" ? 2 : topology == "air.point" ? 1 : 0;
	if (nv < 1 || nv > 256 || np < 1 || np > 512 || !l.corners)
		return "a mesh of " + std::to_string(nv) + " vertices and " + std::to_string(np) + " primitives (" + topology + "): 1-256, 1-512 of points, lines or triangles";
	l.nv = static_cast<unsigned>(nv), l.np = static_cast<unsigned>(np);
	for (unsigned part = 0; part < 2; part++)
		for (const MDOperand &op : cast<MDNode>(info->getOperand(1 + part))->operands()) {
			const auto *m = cast<MDNode>(op);
			const std::string kind = mdString(m, 0);
			uint32_t &bytes = part ? l.primitiveBytes : l.vertexBytes;
			if (kind == (part ? "air.mesh_primitive_data" : "air.mesh_vertex_data")) {
				MeshMember v = {bytes, 0, false, mdString(m, 2)};
				const std::string type = mdAfter(m, "air.arg_type_name");
				if (!(v.words = meshWords(type, v.real)))
					return "a mesh value of type " + type + " is not supported yet";
				bytes += 4 * v.words;
				(part ? l.primitiveData : l.vertexData)[mdInt(m, 1)] = v;
			} else if (part && kind == "air.render_target_array_index") {
				l.layer = static_cast<int>(bytes), bytes += 4;
			} else if (part && kind == "air.viewport_array_index") {
				l.viewport = static_cast<int>(bytes), bytes += 4;
			} else if (part && kind == "air.primitive_id") {
				l.id = static_cast<int>(bytes), bytes += 4;
			} else if (!part && kind == "air.clip_distance") {
				l.clips = 1;
				for (unsigned k = 1; k + 1 < m->getNumOperands(); k++)
					if (mdString(m, k) == "air.clip_distance_array_size")
						l.clips = static_cast<unsigned>(mdInt(m, k + 1));
				if (l.clips < 1 || l.clips > 8)
					return std::to_string(l.clips) + " clip distances: 1-8";
				l.clip = static_cast<int>(bytes), bytes += 4 * l.clips;
			} else if (part && kind == "air.primitive_culled") {
				l.culled = static_cast<int>(bytes), bytes += 4;
			} else if (kind != "air.position" && kind != "air.point_size") {   // (points are a pixel, as an ordinary draw's here)
				return "mesh output " + kind + " is not supported yet";
			}
		}
	l.primitives = l.vertices + (l.nv + 1) * l.vertexBytes;
	l.indices = l.primitives + (l.np + 1) * l.primitiveBytes;
	l.stride = (l.indices + l.corners * l.np + 4 + 63) & ~63u;   // (+ 4: four indices set at once at the one too many)
	return "";
}

// The vertex function that draws a mesh function's records (buffer 0), as AIR with its metadata: translateShader() does the rest.
static Function *meshVertex(Module &m, StringRef name, const MeshLayout &l, const MDNode *&md) {
	LLVMContext &ctx = m.getContext();
	IRBuilder<> b(ctx);
	Type *i32 = b.getInt32Ty(), *f32 = b.getFloatTy(), *i8 = b.getInt8Ty();
	auto str = [&](StringRef s) { return static_cast<Metadata *>(MDString::get(ctx, s)); };
	auto num = [&](unsigned v) { return static_cast<Metadata *>(ConstantAsMetadata::get(b.getInt32(v))); };
	auto typeOf = [&](const MeshMember &v) {
		Type *e = v.real ? f32 : i32;
		return v.words == 1 ? e : static_cast<Type *>(FixedVectorType::get(e, v.words));
	};
	SmallVector<Type *, 18> types = {FixedVectorType::get(f32, 4)};
	SmallVector<Metadata *, 18> outputs = {MDNode::get(ctx, {str("air.position")})};
	for (const auto *data : {&l.vertexData, &l.primitiveData})
		for (const auto &[n, v] : *data) {
			types.push_back(typeOf(v));
			outputs.push_back(MDNode::get(ctx, {str("air.vertex_output"), str(v.name)}));
		}
	std::vector<int> words;   // a primitive's, as vertex outputs of their own kind
	auto word = [&](int at, std::initializer_list<Metadata *> kind) {
		if (at >= 0)
			words.push_back(at), types.push_back(i32), outputs.push_back(MDNode::get(ctx, SmallVector<Metadata *, 2>(kind)));
	};
	word(l.layer, {str("air.render_target_array_index")});
	word(l.viewport, {str("air.viewport_array_index")});
	word(l.id, {str("air.vertex_output"), str(kPrimitiveId)});
	if (l.clip >= 0) {
		types.push_back(ArrayType::get(f32, l.clips));
		outputs.push_back(MDNode::get(ctx, {str("air.clip_distance")}));
	}
	PointerType *constant = PointerType::get(ctx, 2);
	StructType *result = StructType::get(ctx, types);
	Function *f = Function::Create(FunctionType::get(result, {i32, constant}, false), GlobalValue::ExternalLinkage, name, &m);
	b.SetInsertPoint(BasicBlock::Create(ctx, "", f));
	Value *id = f->getArg(0), *corner = b.CreateURem(id, b.getInt32(l.corners)), *whole = b.CreateUDiv(id, b.getInt32(l.corners));
	Value *p = b.CreateURem(whole, b.getInt32(l.np)), *record = b.CreateUDiv(whole, b.getInt32(l.np));
	Value *base = b.CreateGEP(i8, f->getArg(1), b.CreateMul(b.CreateZExt(record, b.getInt64Ty()), b.getInt64(l.stride)));
	auto load = [&](Type *t, Value *at, unsigned align) { return b.CreateAlignedLoad(t, b.CreateGEP(i8, base, b.CreateZExt(at, b.getInt64Ty())), Align(align)); };
	auto in = [&](uint32_t start, uint32_t bytes, Value *n) { return b.CreateAdd(b.CreateMul(n, b.getInt32(bytes)), b.getInt32(start)); };
	Value *index = load(i8, b.CreateAdd(in(l.indices, l.corners, p), corner), 1);
	Value *v = in(l.vertices, l.vertexBytes, b.CreateBinaryIntrinsic(Intrinsic::umin, b.CreateZExt(index, i32), b.getInt32(l.nv - 1)));
	Value *prim = in(l.primitives, l.primitiveBytes, p);
	Value *drawn = b.CreateICmpULT(p, load(i32, b.getInt32(0), 4));
	if (l.culled >= 0)
		drawn = b.CreateAnd(drawn, b.CreateICmpEQ(load(i32, b.CreateAdd(prim, b.getInt32(l.culled)), 4), b.getInt32(0)));
	// one the function did not make: a point outside the view, all its corners there
	Constant *two = ConstantFP::get(f32, 2.0), *one = ConstantFP::get(f32, 1.0);
	Value *r = b.CreateInsertValue(PoisonValue::get(result), b.CreateSelect(drawn, load(types[0], v, 4), ConstantVector::get({two, two, two, one})), 0);
	unsigned n = 1;
	for (const auto &[k, member] : l.vertexData)
		r = b.CreateInsertValue(r, load(types[n], b.CreateAdd(v, b.getInt32(member.at)), 4), n), n++;
	for (const auto &[k, member] : l.primitiveData)
		r = b.CreateInsertValue(r, load(types[n], b.CreateAdd(prim, b.getInt32(member.at)), 4), n), n++;
	for (int at : words)
		r = b.CreateInsertValue(r, load(i32, b.CreateAdd(prim, b.getInt32(static_cast<uint32_t>(at))), 4), n), n++;
	if (l.clip >= 0)
		r = b.CreateInsertValue(r, load(types[n], b.CreateAdd(v, b.getInt32(static_cast<uint32_t>(l.clip))), 4), n);
	b.CreateRet(r);
	MDNode *inputs = MDNode::get(ctx, {MDNode::get(ctx, {num(0), str("air.vertex_id")}),
	                                   MDNode::get(ctx, {num(1), str("air.buffer"), str("air.location_index"), num(0), num(1), str("air.read")})});
	md = MDNode::get(ctx, {ConstantAsMetadata::get(f), MDNode::get(ctx, outputs), inputs});
	return f;
}

// Its calls inlined into `f`, so that every use of the mesh handle and the payload is in one function.
static std::string inlineAll(Function &f) {
	for (bool again = true; again;) {
		again = false;
		for (Instruction &i : instructions(f))
			if (auto *c = dyn_cast<CallInst>(&i); c && c->getCalledFunction() && !c->getCalledFunction()->isDeclaration()) {
				InlineFunctionInfo ifi;
				if (c->getCalledFunction() == &f || !InlineFunction(*c, ifi).isSuccess())
					return "cannot inline " + c->getCalledFunction()->getName().str();
				again = true;
				break;
			}
	}
	return "";
}

// The payload (AIR's address space 6) as device memory (1): every pointer to it retyped, its copies made again.
// (Metal has no atomics on a payload.)
static std::string payloadInMemory(Function &f) {
	LLVMContext &ctx = f.getContext();
	PointerType *payload = PointerType::get(ctx, 6), *device = PointerType::get(ctx, 1);
	SmallVector<CallInst *, 8> calls;
	for (Instruction &i : instructions(f)) {
		if (isa<AddrSpaceCastInst>(i) && (i.getType() == payload || i.getOperand(0)->getType() == payload))
			return "a payload pointer cast to another address space is not supported yet";
		if (auto *c = dyn_cast<CallInst>(&i); c && any_of(c->args(), [&](const Use &u) { return u->getType() == payload || u->getType() == device; }))
			calls.push_back(c);
		for (Use &u : i.operands())
			if (u->getType() == payload && isa<Constant>(u.get())) {
				if (!isa<ConstantPointerNull>(u.get()) && !isa<UndefValue>(u.get()))
					return "a constant payload pointer is not supported yet";
				u.set(isa<ConstantPointerNull>(u.get()) ? static_cast<Constant *>(ConstantPointerNull::get(device)) : PoisonValue::get(device));
			}
		if (i.getType() == payload)
			i.mutateType(device);
	}
	for (CallInst *c : calls) {
		Function *callee = c->getCalledFunction();
		if (!callee || !is_contained(callee->getFunctionType()->params(), payload))
			continue;
		IRBuilder<> b(c);
		if (auto *t = dyn_cast<MemTransferInst>(c)) {
			b.CreateMemCpy(t->getRawDest(), t->getDestAlign(), t->getRawSource(), t->getSourceAlign(), t->getLength(), t->isVolatile());
		} else if (auto *s = dyn_cast<MemSetInst>(c)) {
			b.CreateMemSet(s->getRawDest(), s->getValue(), s->getLength(), s->getDestAlign(), s->isVolatile());
		} else {
			return callee->getName().str() + " on a payload is not supported yet";
		}
		c->eraseFromParent();
	}
	return "";
}

// The mesh or object function `air` (its record in !air.mesh or !air.object: `md`) as a function translate() takes for a kernel, under the
// same name: `air` and `args` become its and its arguments', `note` what the host has to know (RDNA4_MTLC_MESH).
static std::string meshKernel(Module &m, Function *&air, const MDNode *md, bool mesh, const MDNode *&args, uint32_t note[RDNA4_MTLC_MESH_WORDS]) {
	LLVMContext &ctx = m.getContext();
	const auto *inputs = md->getNumOperands() > 2 ? dyn_cast<MDNode>(md->getOperand(2)) : nullptr;
	if (!inputs || !air->getReturnType()->isVoidTy())
		return "the mesh or object function's metadata is not as expected";
	MeshLayout l;
	if (mesh)
		if (std::string why = meshLayout(inputs, l); !why.empty())
			return why;
	if (std::string why = inlineAll(*air); !why.empty())
		return why;

	// The arguments: those a kernel has too stay the new function's, the rest are made in its entry.
	IRBuilder<> b(ctx);
	Type *i32 = b.getInt32Ty(), *i64 = b.getInt64Ty(), *i8 = b.getInt8Ty(), *uint3 = FixedVectorType::get(i32, 3);
	PointerType *constant = PointerType::get(ctx, 2), *device = PointerType::get(ctx, 1);
	auto str = [&](StringRef s) { return static_cast<Metadata *>(MDString::get(ctx, s)); };
	auto num = [&](unsigned v) { return static_cast<Metadata *>(ConstantAsMetadata::get(b.getInt32(v))); };
	SmallVector<Type *, 24> params;
	SmallVector<Metadata *, 24> records;
	std::map<unsigned, unsigned> kept;      // argument -> the new function's
	std::map<unsigned, std::string> made;   // argument -> what it is
	uint32_t used = 0, payloadBytes = 0;
	static const char *const own[] = {"air.mesh", "air.payload", "air.mesh_grid_properties", "air.threadgroup_position_in_grid", "air.thread_position_in_grid",
	                                  "air.threads_per_grid", "air.threadgroups_per_grid", "air.threads_per_threadgroup", "air.simdgroups_per_threadgroup",
	                                  "air.quadgroups_per_threadgroup", "air.amplification_id", "air.amplification_count"};
	for (const MDOperand &op : inputs->operands()) {
		const auto *a = cast<MDNode>(op);
		const unsigned index = static_cast<unsigned>(mdInt(a, 0));
		const std::string kind = mdString(a, 1);
		if (index >= air->arg_size())
			return "the mesh or object function's metadata is not as expected";
		bool unused = false;
		for (unsigned k = 2; k < a->getNumOperands(); k++) {
			unused |= mdString(a, k) == "air.arg_unused";
			if (kind == "air.payload" && k + 1 < a->getNumOperands() && mdString(a, k) == "air.arg_type_size")
				payloadBytes = static_cast<uint32_t>(mdInt(a, k + 1));
			if (kind != "air.texture" && kind != "air.sampler" && k + 1 < a->getNumOperands() && mdString(a, k) == "air.location_index" &&
			    air->getArg(index)->getType() != PointerType::get(ctx, 3) && mdInt(a, k + 1) >= 0 && mdInt(a, k + 1) < 32)
				used |= 1u << mdInt(a, k + 1);
		}
		if (unused || is_contained(own, kind)) {
			made[index] = unused && kind != "air.payload" ? "" : kind;
			continue;
		}
		SmallVector<Metadata *, 24> record(a->op_begin(), a->op_end());
		record[0] = num(static_cast<unsigned>(params.size()));
		records.push_back(MDNode::get(ctx, record));
		kept[index] = static_cast<unsigned>(params.size());
		params.push_back(air->getArg(index)->getType());
	}
	if (kept.size() + made.size() != air->arg_size())
		return "not every argument of the mesh or object function is described";
	const unsigned infoAt = static_cast<unsigned>(__builtin_ctzll(~static_cast<uint64_t>(used)));
	if (infoAt >= RDNA4_MTLC_MAX_BUFFERS)
		return "a mesh or object function that uses every buffer index is not supported yet";
	auto also = [&](Type *t, std::initializer_list<Metadata *> what) {
		SmallVector<Metadata *, 8> record = {num(static_cast<unsigned>(params.size()))};
		record.append(what);
		records.push_back(MDNode::get(ctx, record));
		params.push_back(t);
		return static_cast<unsigned>(params.size() - 1);
	};
	const unsigned pInfo = also(constant, {str("air.buffer"), str("air.location_index"), num(infoAt), num(1), str("air.read")});
	const unsigned pGroup = also(uint3, {str("air.threadgroup_position_in_grid")}), pItem = also(uint3, {str("air.thread_position_in_threadgroup")});
	const unsigned pSize = also(uint3, {str("air.dispatch_threads_per_threadgroup")}), pIndex = also(i32, {str("air.thread_index_in_threadgroup")});

	const std::string name = air->getName().str();
	air->setName(name + ".body");
	Function *f = Function::Create(FunctionType::get(b.getVoidTy(), params, false), GlobalValue::ExternalLinkage, name, &m);
	for (const auto &[from, to] : kept)   // (byval arrays of textures, no-alias buffers)
		f->addParamAttrs(to, AttrBuilder(ctx, air->getAttributes().getParamAttrs(from)));
	b.SetInsertPoint(BasicBlock::Create(ctx, "", f));
	auto info = [&](Type *t, unsigned at) { return b.CreateAlignedLoad(t, b.CreateConstGEP1_32(i8, f->getArg(pInfo), at), Align(4)); };
	auto address = [&](unsigned at, Value *n, Value *stride) {   // the n-th of the pieces whose address Info holds at `at`
		return b.CreateIntToPtr(b.CreateAdd(info(i64, at), b.CreateMul(b.CreateZExt(n, i64), b.CreateZExt(stride, i64))), device);
	};
	auto word = [&](Value *p, unsigned n) { return b.CreateConstGEP1_32(i32, p, n); };
	Value *raw = b.CreateExtractElement(f->getArg(pGroup), uint64_t(0)), *item[3], *size[3], *groups[3], *threads[3], *pos[3], *tpos[3], *actual[3];
	Value *number = b.CreateAdd(info(i32, MeshInfo::First), raw), *object = raw;   // the threadgroup's number in its grid; its object
	for (unsigned d = 0; d < 3; d++) {
		item[d] = b.CreateExtractElement(f->getArg(pItem), d), size[d] = b.CreateExtractElement(f->getArg(pSize), d);
		groups[d] = info(i32, MeshInfo::Groups + 4 * d);
	}
	if (mesh) {
		// With an object stage the threadgroups of all its grids are numbered on: Table has a grid's x, y, z and its first number for each
		// object, and a threadgroup's object is the last whose first number is not past it (Search: the highest power of two below their count).
		Value *objects = info(i32, MeshInfo::Objects), *top = info(i32, MeshInfo::Search);
		BasicBlock *entry = b.GetInsertBlock(), *loop = BasicBlock::Create(ctx, "search", f), *found = BasicBlock::Create(ctx, "found", f),
		           *go = BasicBlock::Create(ctx, "go", f);
		b.CreateCondBr(b.CreateICmpNE(objects, b.getInt32(0)), loop, go);
		b.SetInsertPoint(loop);
		PHINode *at = b.CreatePHI(i32, 2), *bit = b.CreatePHI(i32, 2);
		at->addIncoming(b.getInt32(0), entry), bit->addIncoming(top, entry);
		Value *next = b.CreateBinaryIntrinsic(Intrinsic::umin, b.CreateAdd(at, bit), b.CreateSub(objects, b.getInt32(1)));
		Value *first = b.CreateAlignedLoad(i32, word(address(MeshInfo::Table, next, b.getInt32(16)), 3), Align(4));
		Value *to = b.CreateSelect(b.CreateICmpULE(first, number), next, at), *half = b.CreateLShr(bit, 1);
		at->addIncoming(to, loop), bit->addIncoming(half, loop);
		b.CreateCondBr(b.CreateICmpNE(half, b.getInt32(0)), loop, found);
		b.SetInsertPoint(found);
		Value *grid = address(MeshInfo::Table, to, b.getInt32(16)), *its[4];
		for (unsigned d = 0; d < 4; d++)
			its[d] = b.CreateAlignedLoad(i32, word(grid, d), Align(4));
		Value *local = b.CreateSub(number, its[3]);
		b.CreateBr(go);
		b.SetInsertPoint(go);
		auto either = [&](Value *without, Value *with) {
			PHINode *p = b.CreatePHI(i32, 2);
			p->addIncoming(without, entry), p->addIncoming(with, found);
			return p;
		};
		object = either(b.getInt32(0), to), number = either(number, local);
		for (unsigned d = 0; d < 3; d++)
			groups[d] = either(groups[d], its[d]);
	}
	Value *row = b.CreateUDiv(number, groups[0]);
	pos[0] = b.CreateSub(number, b.CreateMul(row, groups[0])), pos[2] = b.CreateUDiv(row, groups[1]);
	pos[1] = b.CreateSub(row, b.CreateMul(pos[2], groups[1]));
	Value *inside = b.getTrue(), *count = b.getInt32(1);
	for (unsigned d = 0; d < 3; d++) {
		Value *start = b.CreateMul(pos[d], size[d]);
		tpos[d] = b.CreateAdd(start, item[d]);
		threads[d] = mesh ? b.CreateMul(groups[d], size[d]) : info(i32, MeshInfo::Threads + 4 * d);   // (an object grid need not be whole groups)
		actual[d] = mesh ? size[d] : b.CreateBinaryIntrinsic(Intrinsic::umin, size[d], b.CreateSub(threads[d], start));
		inside = mesh ? inside : b.CreateAnd(inside, b.CreateICmpULT(tpos[d], threads[d]));
		count = b.CreateMul(count, actual[d]);
	}
	Value *record = nullptr, *payload = nullptr, *grid = nullptr;
	// no primitives until the function says how many, no mesh threadgroups until it says so
	Value *&count0 = mesh ? record : grid;
	count0 = mesh ? address(MeshInfo::Records, raw, b.getInt32(l.stride)) : address(MeshInfo::Table, raw, b.getInt32(16));
	BasicBlock *zero = BasicBlock::Create(ctx, "zero", f), *zeroed = BasicBlock::Create(ctx, "zeroed", f);
	b.CreateCondBr(b.CreateICmpEQ(f->getArg(pIndex), b.getInt32(0)), zero, zeroed);
	b.SetInsertPoint(zero);
	b.CreateAlignedStore(b.getInt32(0), count0, Align(4));
	b.CreateBr(zeroed);
	b.SetInsertPoint(zeroed);
	b.CreateCall(m.getOrInsertFunction("air.wg.barrier", FunctionType::get(b.getVoidTy(), {i32, i32}, false)), {b.getInt32(1), b.getInt32(1)});
	payload = b.CreateIntToPtr(b.CreateAdd(info(i64, MeshInfo::Payloads), b.CreateMul(b.CreateZExt(object, i64), b.CreateZExt(info(i32, MeshInfo::PayloadStride), i64))),
	                           PointerType::get(ctx, 6));
	SmallVector<Value *, 24> call;
	for (unsigned i = 0; i < air->arg_size(); i++) {
		Type *t = air->getArg(i)->getType();
		if (const auto k = kept.find(i); k != kept.end()) {
			call.push_back(f->getArg(k->second));
			continue;
		}
		const std::string &kind = made[i];
		auto per = [&](unsigned n) { return b.CreateUDiv(b.CreateAdd(count, b.getInt32(n - 1)), b.getInt32(n)); };
		Value *v = kind == "air.threadgroup_position_in_grid" ? asType(b, t, pos)
		         : kind == "air.thread_position_in_grid"      ? asType(b, t, tpos)
		         : kind == "air.threads_per_grid"             ? asType(b, t, threads)
		         : kind == "air.threadgroups_per_grid"        ? asType(b, t, groups)
		         : kind == "air.threads_per_threadgroup"      ? asType(b, t, actual)
		         : kind == "air.payload"                      ? payload
		         : !t->isIntegerTy()                          ? PoisonValue::get(t)   // (the handles, and what goes unused)
		         : kind == "air.simdgroups_per_threadgroup"   ? b.CreateZExtOrTrunc(per(32), t)
		         : kind == "air.quadgroups_per_threadgroup"   ? b.CreateZExtOrTrunc(per(4), t)
		         : mesh && kind == "air.amplification_id"     ? b.CreateZExtOrTrunc(info(i32, MeshInfo::View), t)
		         : mesh && kind == "air.amplification_count"  ? b.CreateZExtOrTrunc(info(i32, MeshInfo::Views), t)
		                                                      : ConstantInt::get(t, 0);
		if (!v || v->getType() != t)
			return "argument " + std::to_string(i) + " (" + kind + "): an unsupported type";
		call.push_back(v);
	}
	BasicBlock *run = BasicBlock::Create(ctx, "run", f), *done = BasicBlock::Create(ctx, "done", f);
	b.CreateCondBr(inside, run, done);
	b.SetInsertPoint(run);
	b.CreateCall(air, call);
	b.CreateBr(done);
	b.SetInsertPoint(done);
	b.CreateRetVoid();
	if (std::string why = inlineAll(*f); !why.empty())
		return why;
	air->eraseFromParent();
	air = f;

	// What the function hands to its handles, stored: the calls' own arguments say which vertex or primitive, held to the record.
	SmallVector<CallInst *, 64> calls;
	for (Instruction &i : instructions(*f))
		if (auto *c = dyn_cast<CallInst>(&i); c && c->getCalledFunction() && c->getCalledFunction()->getName().starts_with("air.")) {
			const StringRef callee = c->getCalledFunction()->getName();
			if (callee == "air.wg.barrier" || callee == "air.simdgroup.barrier") {   // the payload's flag (mem_object_data, 16): device memory's
				if (const auto *flags = dyn_cast<ConstantInt>(c->getArgOperand(0)); flags && flags->getZExtValue() & 16)
					c->setArgOperand(0, ConstantInt::get(flags->getType(), (flags->getZExtValue() & ~16ull) | 1));
			} else if (callee.contains("_mesh")) {
				calls.push_back(c);
			}
		}
	for (CallInst *c : calls) {
		b.SetInsertPoint(c);
		StringRef callee = c->getCalledFunction()->getName().drop_front(strlen("air."));
		auto argument = [&](unsigned k) { return b.CreateZExtOrTrunc(c->getArgOperand(k), i32); };
		auto held = [&](unsigned k, unsigned most) { return b.CreateBinaryIntrinsic(Intrinsic::umin, argument(k), b.getInt32(most)); };
		auto place = [&](uint32_t start, uint32_t bytes, Value *n) {
			return b.CreateGEP(i8, record, b.CreateAdd(b.CreateMul(b.CreateZExt(n, i64), b.getInt64(bytes)), b.getInt64(start)));
		};
		if (!mesh) {
			if (callee != "set_threadgroups_per_grid_mesh_properties")
				return c->getCalledFunction()->getName().str() + " is not supported yet";
			Value *to = c->getArgOperand(1);
			for (unsigned d = 0; d < 3; d++)
				b.CreateAlignedStore(b.CreateExtractElement(to, d), word(grid, d), Align(4));
		} else if (callee == "set_primitive_count_mesh") {
			b.CreateAlignedStore(held(1, l.np), record, Align(4));
		} else if (callee == "set_position_mesh") {
			b.CreateAlignedStore(c->getArgOperand(2), place(l.vertices, l.vertexBytes, held(1, l.nv)), Align(4));
		} else if (callee.starts_with("set_vertex_data_mesh.") || callee.starts_with("set_primitive_data_mesh.")) {
			const bool vertex = callee.starts_with("set_vertex");
			const auto &data = vertex ? l.vertexData : l.primitiveData;
			const auto *which = dyn_cast<ConstantInt>(c->getArgOperand(1));
			const auto member = which ? data.find(which->getSExtValue()) : data.end();
			Value *v = c->getArgOperand(3);
			auto *vt = dyn_cast<FixedVectorType>(v->getType());
			Type *e = v->getType()->getScalarType();
			if (member == data.end() || member->second.words != (vt ? vt->getNumElements() : 1) || member->second.real != e->isFloatingPointTy() ||
			    !(e->isFloatTy() || e->isHalfTy() || (e->isIntegerTy() && e->getIntegerBitWidth() <= 32)))
				return c->getCalledFunction()->getName().str() + ": a value that is not as the mesh describes it";
			Type *wide = member->second.real ? b.getFloatTy() : i32;
			wide = vt ? static_cast<Type *>(FixedVectorType::get(wide, vt->getNumElements())) : wide;
			v = member->second.real ? b.CreateFPCast(v, wide) : b.CreateZExt(v, wide);
			b.CreateAlignedStore(v, place((vertex ? l.vertices : l.primitives) + member->second.at, vertex ? l.vertexBytes : l.primitiveBytes, held(2, vertex ? l.nv : l.np)), Align(4));
		} else if (callee == "set_index_mesh" || callee.starts_with("set_indices_mesh.")) {
			b.CreateAlignedStore(c->getArgOperand(2), place(l.indices, 1, held(1, l.corners * l.np)), Align(1));
		} else if (const int at = callee.starts_with("set_render_target_array_index_mesh") ? l.layer
		                        : callee.starts_with("set_viewport_array_index_mesh")      ? l.viewport
		                        : callee.starts_with("set_primitive_id_mesh")              ? l.id
		                        : callee.starts_with("set_primitive_culled_mesh")          ? l.culled : -1; at >= 0) {
			b.CreateAlignedStore(argument(2), place(l.primitives + static_cast<uint32_t>(at), l.primitiveBytes, held(1, l.np)), Align(4));
		} else if (callee.starts_with("set_clip_distance_mesh") && l.clip >= 0) {   // which, the vertex, the distance
			Value *which = b.CreateBinaryIntrinsic(Intrinsic::umin, argument(1), b.getInt32(l.clips - 1));
			Value *of = place(l.vertices + static_cast<uint32_t>(l.clip), l.vertexBytes, held(2, l.nv));
			b.CreateAlignedStore(b.CreateFPCast(c->getArgOperand(3), b.getFloatTy()), b.CreateGEP(b.getFloatTy(), of, which), Align(4));
		} else if (!callee.starts_with("set_point_size_mesh")) {
			return c->getCalledFunction()->getName().str() + " is not supported yet";
		}
		c->eraseFromParent();
	}
	if (std::string why = payloadInMemory(*f); !why.empty())
		return why;

	args = MDNode::get(ctx, records);
	uint32_t most[2] = {};   // what the function's attributes promise: threadgroups an object's grid has, threads a threadgroup has
	for (unsigned k = 3; k < md->getNumOperands(); k++)
		if (const auto *a = dyn_cast<MDNode>(md->getOperand(k))) {
			if (mdString(a, 0) == "air.max_mesh_work_groups")
				most[0] = static_cast<uint32_t>(mdInt(a, 1));
			else if (mdString(a, 0) == "air.max_work_group_size")
				most[1] = static_cast<uint32_t>(mdInt(a, 1));
		}
	const uint32_t words[RDNA4_MTLC_MESH_WORDS] = {RDNA4_MTLC_MESH, infoAt, l.nv, l.np, l.corners, l.stride, payloadBytes, most[0], most[1]};
	memcpy(note, words, sizeof words);
	return "";
}
