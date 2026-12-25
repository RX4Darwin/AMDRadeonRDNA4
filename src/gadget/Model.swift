// Model.swift: the state the menu bar item and its popover show, refreshed every two seconds; the release check every six hours.

import Foundation
import SwiftUI
import UserNotifications
import ServiceManagement

@MainActor
final class GadgetModel: ObservableObject {
    @Published var gpus: [GPUReading] = []
    @Published var history: [Double] = []           // the first GPU's temperature, the last two minutes
    @Published var powerHistory: [Double] = []
    @Published var installed: String?
    @Published var build: String?
    @Published var releases: [Release] = []
    @Published var checkError: String?
    @Published var busy: String?                    // what is running (download, install, ...)
    @Published var log = ""
    @AppStorage("showPower") var showPower = true
    @AppStorage("includePrereleases") var includePrereleases = false
    @AppStorage("notifiedTag") var notifiedTag = ""

    private var timer: Timer?
    private var lastCheck = Date.distantPast

    init() {
        refreshDriver()
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        Task { await checkReleases() }
    }

    private func tick() {
        sample()
        if Date().timeIntervalSince(lastCheck) > 6 * 3600 {
            Task { await checkReleases() }
        }
    }

    func sample() {
        gpus = Sensors.read()
        if let t = gpus.first?.temperature {
            history = Array((history + [t]).suffix(60))
        }
        if let p = gpus.first?.powerW {
            powerHistory = Array((powerHistory + [p]).suffix(60))
        }
    }

    func refreshDriver() {
        installed = Driver.installedVersion()
        build = Driver.build()
    }

    /// The newest release (pre-releases if asked for), and whether it is newer than what is installed.
    var latest: Release? { releases.first { includePrereleases || !$0.prerelease } }
    var updateAvailable: Bool {
        guard let l = latest else { return false }
        guard let i = installed else { return true }
        return Driver.older(i, than: l.version)
    }

    func checkReleases() async {
        lastCheck = Date()
        do {
            releases = try await Driver.releases()
            checkError = nil
        } catch {
            checkError = error.localizedDescription
            return
        }
        if updateAvailable, let l = latest, l.tag_name != notifiedTag {
            notifiedTag = l.tag_name
            let c = UNMutableNotificationContent()
            c.title = String(localized: "AMDRadeonRDNA4 \(l.version) is out")
            c.body = installed.map { String(localized: "You have \($0). Open RDNA4 Gadget to update.") } ?? String(localized: "Open RDNA4 Gadget to install it.")
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: l.tag_name, content: c, trigger: nil))
        }
    }

    func install(_ release: Release) {
        guard busy == nil else { return }
        busy = String(localized: "Downloading \(release.tag_name)…")
        Task {
            do {
                let dir = try await Driver.fetch(release)
                busy = String(localized: "Installing \(release.tag_name)…")
                let dry = ProcessInfo.processInfo.environment["RDNA4GADGET_DRYRUN"] == "1"
                log = try Driver.install(from: dir, dryRun: dry) + "\n" + (dry ? String(localized: "(dry run: nothing written)") : String(localized: "Restart to use \(release.version)."))
            } catch {
                log = String(localized: "Not installed: \(error.localizedDescription)")
            }
            busy = nil
            refreshDriver()
        }
    }

    func uninstall() {
        guard busy == nil else { return }
        busy = String(localized: "Removing the driver…")
        do {
            log = try Driver.uninstall() + "\n" + String(localized: "Restart to finish.")
        } catch {
            log = String(localized: "Not removed: \(error.localizedDescription)")
        }
        busy = nil
        refreshDriver()
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            objectWillChange.send()
        }
    }
}
