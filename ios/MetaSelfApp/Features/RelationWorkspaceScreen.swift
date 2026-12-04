import MetaSelfCore
import SwiftUI

struct RelationWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @State private var people: [RelationPersonRecord]?
    @State private var problem: String?

    private var primaryPersonID: String? {
        people?.first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .compare("BC", options: [.caseInsensitive, .widthInsensitive]) == .orderedSame
        }?.id
    }

    private var orderedPeople: [RelationPersonRecord] {
        let people = people ?? []
        guard let primaryPersonID, let primary = people.first(where: { $0.id == primaryPersonID }) else { return people }
        return [primary] + people.filter { $0.id != primaryPersonID }
    }

    var body: some View {
        Group {
            if let people, people.count == 1, let person = people.first {
                personScreen(person)
            } else {
                directory
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
    }

    private func personScreen(_ person: RelationPersonRecord) -> some View {
        RelationPersonScreen(person: person, isPrimaryPerson: person.id == primaryPersonID)
    }

    private var directory: some View {
        List {
            Section {
                if let people, people.isEmpty {
                    ContentUnavailableView {
                        Label("还没有关系人", systemImage: "person.2")
                    }
                }
                ForEach(orderedPeople) { person in
                    NavigationLink {
                        personScreen(person)
                    } label: {
                        Label(person.name, systemImage: "photo.on.rectangle")
                            .frame(minHeight: 44)
                    }
                    .accessibilityLabel(person.name)
                    .accessibilityIdentifier("relation-person-" + person.id)
                }
            }.metaselfRowSurface()
            if let problem {
                Button("重试") { Task { await load() } }
                Text(problem).foregroundStyle(.secondary)
            } else if people == nil {
                ProgressView("正在读取人物")
            }
        }.metaselfSurface()
        .navigationTitle("")
        .refreshable { await session.synchronize(); await load() }
    }

    private func load() async {
        do {
            people = try await session.authorized { try await $0.relationPeople(token: $1) }
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }
}

private struct RelationLogScreen: View {
    @Environment(AppSession.self) private var session
    @State private var logs: [RelationLogRecord]?
    @State private var person = ""
    @State private var happened = ""
    @State private var feeling = 0
    @State private var adding = false
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        List {
            if adding {
                Section("记一条") {
                    TextField("人物", text: $person).disabled(saving)
                    TextField("发生了什么", text: $happened, axis: .vertical).disabled(saving)
                    Picker("感受", selection: $feeling) {
                        Text("未填写").tag(0)
                        ForEach(1...5, id: \.self) { Text("\($0) 分").tag($0) }
                    }.disabled(saving)
                    Button("保存") { Task { await save() } }
                        .disabled(saving || (person.isEmpty && happened.isEmpty && feeling == 0))
                }.metaselfRowSurface()
            }
            if let problem { Text(problem).foregroundStyle(.secondary) }
            ForEach(logs ?? []) { log in
                VStack(alignment: .leading, spacing: 6) {
                    Text(log.person ?? "关系记录").font(.headline)
                    if let happened = log.happened { Text(happened) }
                    if let feeling = log.feeling { Text("感受 \(feeling) / 5") }
                    Text(log.writtenOn, style: .date).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if logs?.isEmpty == true { Text("暂无关系日志").foregroundStyle(.secondary) }
        }.metaselfSurface()
        .navigationTitle("关系日志")
        .toolbar { Button("记一条", systemImage: "plus") { adding.toggle() }.disabled(saving) }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await session.synchronize(); await load() }
    }

    private func load() async {
        do {
            logs = try await session.authorized { try await $0.relationLog(token: $1) }
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            let item = try await session.authorized {
                try await $0.addRelationLog(person: person, happened: happened, feeling: feeling == 0 ? nil : feeling, token: $1)
            }
            logs = [item] + (logs ?? [])
            person = ""
            happened = ""
            feeling = 0
            adding = false
            problem = nil
        } catch { problem = appErrorMessage(error) }
    }
}
