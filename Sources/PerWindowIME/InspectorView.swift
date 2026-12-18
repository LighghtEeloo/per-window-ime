import ServiceManagement
import SwiftUI

struct InspectorView: View {
    @ObservedObject var model: InspectorModel
    @State private var showWindows = true
    private var data: Inspection { model.value }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let plan = data.plan {
                        DisclosureGroup {
                            decision(plan)
                        } label: {
                            HStack {
                                Text("inspect.plan").fontWeight(.medium)
                                Spacer()
                                Text(rule(plan.rule)).foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                    }
                    DisclosureGroup {
                        detail("inspect.failures", String(data.selections.failures))
                        detail("inspect.retries", String(data.selections.retries))
                        detail("inspect.peak", String(data.selections.peakPerSecond))
                        note("inspect.counting")
                    } label: {
                        heading("inspect.requests", data.selections.requests)
                    }
                    Divider()
                    DisclosureGroup(isExpanded: $showWindows) {
                        windows
                    } label: {
                        heading("inspect.windows", data.windows.count)
                    }
                    Divider()
                    DisclosureGroup {
                        inventory
                    } label: {
                        heading("inspect.sources", data.sources.count)
                    }
                    Divider()
                    DisclosureGroup {
                        if data.excluded.isEmpty { note("inspect.noneExcluded") }
                        ForEach(data.excluded) { app in
                            VStack(alignment: .leading, spacing: 2) {
                                if let name = app.name { Text(verbatim: name) }
                                Text(verbatim: app.id).font(.callout.monospaced()).textSelection(.enabled)
                                    .foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                        }
                    } label: {
                        heading("exclude", data.excluded.count)
                    }
                    Divider()
                    DisclosureGroup {
                        runtime
                    } label: {
                        heading("inspect.runtime")
                    }
                }
                .disclosureGroupStyle(InspectorDisclosureStyle())
                .padding(.horizontal, 12)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "macwindow").foregroundStyle(.secondary)
                Text(verbatim: data.active?.process.name ?? data.front?.name ?? "—")
                    .font(.title3.weight(.semibold))
                if let active = data.active {
                    Text(verbatim: "#\(active.id)").font(.title3).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(statusLabel).font(.callout).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 12) {
                summary("inspect.current", data.current)
                summary("inspect.memory", data.active?.record.source)
                summary("inspect.default", data.defaultSource)
            }
        }
    }

    private func rule(_ rule: FocusPlan.Rule) -> LocalizedStringKey {
        switch rule {
        case .newWindow: "inspect.initialize"
        case .remembered: "inspect.restore"
        case .fallback: "inspect.replaced"
        }
    }

    @ViewBuilder private func decision(_ plan: FocusPlan) -> some View {
        detail("inspect.generation", String(plan.generation))
        detail("inspect.before", plan.initial?.rawValue)
        detail("inspect.target", plan.target.rawValue)
        if let old = plan.superseded { detail("inspect.superseded", old.rawValue) }
        detail("inspect.write", String(data.results.count))
        if !data.results.isEmpty {
            detail("inspect.codes", data.results.map { String($0) }.joined(separator: " → "))
        }
        if let pending = data.pending {
            detail("inspect.beforeAttempt", pending.initial?.rawValue)
        }
        if data.active?.record.source != plan.target {
            note("inspect.since")
        }
    }

    private func summary(_ label: LocalizedStringKey, _ id: SourceID?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            Text(verbatim: data.name(id)).font(.body.weight(.medium))
                .textSelection(.enabled).help(id?.rawValue ?? "—")
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var windows: some View {
        if data.windows.isEmpty {
            note("inspect.empty")
        } else {
            ForEach(data.windows) { window in
                let current = window.id == data.focused
                DisclosureGroup {
                    detail("inspect.origin", origin(window.record.origin))
                    detail("inspect.identifier", window.record.source.rawValue)
                    detail(
                        "inspect.available", yesNo(data.sources.contains { $0.id == window.record.source }))
                    processDetails(window.process)
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: window.process.name)
                        Text(verbatim: "#\(window.id)").monospacedDigit().foregroundStyle(.secondary)
                        if current {
                            Text("inspect.focused").font(.caption).foregroundStyle(Color.accentColor)
                        }
                        Spacer(minLength: 6)
                        Text(verbatim: data.name(window.record.source)).multilineTextAlignment(.trailing)
                    }.fontWeight(current ? .semibold : .regular)
                }
            }
            note("inspect.privacy")
        }
    }

    private var inventory: some View {
        VStack(alignment: .leading, spacing: 0) {
            detail(
                "inspect.preferred", data.preferred?.rawValue ?? NSLocalizedString("automatic", comment: ""))
            if let choice = data.preferred, choice != data.defaultSource {
                note("default.missing")
            }
            detail("inspect.default", data.defaultSource?.rawValue)
            detail("inspect.current", data.current?.rawValue)
            ForEach(data.sources) { source in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(verbatim: source.name)
                        if data.current == source.id {
                            Text("inspect.current").font(.caption).foregroundStyle(Color.accentColor)
                        }
                        if data.defaultSource == source.id {
                            Text("inspect.default").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(verbatim: source.id.rawValue).font(.callout.monospaced())
                        .foregroundStyle(.secondary).textSelection(.enabled)
                }.padding(.top, 10)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var runtime: some View {
        VStack(alignment: .leading, spacing: 0) {
            detail("inspect.permission", yesNo(data.trusted))
            detail("enabled", yesNo(!data.paused))
            detail("inspect.icon", yesNo(!data.hidden || !data.trusted))
            detail("login", loginStatus)
            detail("inspect.front", data.front?.name)
            if let front = data.front { processDetails(front) }
            DisclosureGroup {
                ForEach(data.processes) { process in
                    DisclosureGroup {
                        processDetails(process)
                        detail(
                            "inspect.notifications",
                            process.notifications.isEmpty
                                ? NSLocalizedString("inspect.poll", comment: "")
                                : process.notifications.joined(separator: "\n"))
                    } label: {
                        HStack {
                            Text(verbatim: process.name)
                            Spacer()
                            Text(verbatim: "PID \(process.id)").foregroundStyle(.secondary)
                        }
                    }
                }
            } label: {
                heading("inspect.observed", data.processes.count)
            }
            note("inspect.storage")
        }
    }

    @ViewBuilder private func processDetails(_ process: Inspection.Process) -> some View {
        detail("inspect.pid", String(process.id))
        detail("inspect.bundle", process.bundle)
        detail("inspect.excluded", yesNo(data.excluded.contains { $0.id == process.bundle }))
    }

    private func detail(_ label: LocalizedStringKey, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(verbatim: value ?? "—").multilineTextAlignment(.trailing).textSelection(.enabled)
        }.font(.callout).padding(.top, 6)
    }

    private func heading(_ title: LocalizedStringKey, _ count: Int? = nil) -> some View {
        HStack {
            Text(title).fontWeight(.medium)
            Spacer()
            if let count { Text(verbatim: String(count)).foregroundStyle(.secondary).monospacedDigit() }
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
    }

    private var statusColor: Color {
        switch data.state {
        case .matched: .green
        case .failed, .mismatch, .noSource, .skipped(.permission): .orange
        case .skipped: .secondary
        case .verifying, .retrying: .accentColor
        }
    }

    private var statusLabel: LocalizedStringKey {
        switch data.state {
        case .matched: "inspect.matched"
        case .failed: "unavailable"
        case .mismatch: "inspect.mismatch"
        case .noSource: "inspect.noSource"
        case .verifying: "inspect.verifying"
        case .retrying: "inspect.retrying"
        case .skipped(.permission): "inspect.noAccess"
        case .skipped(.paused): "inspect.paused"
        case .skipped(.noApp): "inspect.noApp"
        case .skipped(.nonstandardApp): "inspect.nonstandard"
        case .skipped(.excluded): "inspect.skipped"
        case .skipped(.noWindow): "inspect.noWindow"
        case .skipped(.panel): "inspect.panel"
        case .skipped(.secure): "inspect.secure"
        case .skipped(.changing): "inspect.changing"
        }
    }

    private func origin(_ value: WindowRecord.Origin) -> String {
        switch value {
        case .newWindow: NSLocalizedString("inspect.new", comment: "")
        case .changed: NSLocalizedString("inspect.changed", comment: "")
        case .fallback: NSLocalizedString("inspect.fallback", comment: "")
        }
    }

    private func yesNo(_ value: Bool) -> String {
        value ? NSLocalizedString("inspect.yes", comment: "") : NSLocalizedString("inspect.no", comment: "")
    }

    private var loginStatus: String {
        switch data.login {
        case .enabled: yesNo(true)
        case .notRegistered: yesNo(false)
        case .requiresApproval: NSLocalizedString("inspect.approval", comment: "")
        case .notFound: NSLocalizedString("inspect.notFound", comment: "")
        @unknown default: "—"
        }
    }
}
