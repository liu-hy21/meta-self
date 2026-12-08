import MetaSelfCore
import SwiftUI

struct RelationWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @State private var people: [RelationPersonRecord]?
    @State private var problem: String?

    var body: some View {
        Group {
            if let people {
                let directory = RelationDirectory(people: people, showsPrivateDetails: session.showsPrivateDetails)
                if !session.showsPrivateDetails, let primary = directory.primary {
                    RelationPersonScreen(person: primary, isPrimaryPerson: true)
                } else {
                    directoryList(directory)
                }
            } else if let problem {
                ContentUnavailableView {
                    Label("无法读取角色", systemImage: "exclamationmark.circle")
                } description: {
                    Text(problem)
                } actions: {
                    Button("重试") { Task { await load() } }
                }
            } else {
                ProgressView("正在读取角色")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
    }

    private func directoryList(_ directory: RelationDirectory) -> some View {
        List {
            Section {
                if let primary = directory.primary {
                    personLink(primary, isPrimary: true)
                } else if !session.showsPrivateDetails {
                    ContentUnavailableView {
                        Label("暂无 BC", systemImage: "person.2")
                    }
                }
                ForEach(directory.photoWalls) { wall in
                    NavigationLink {
                        NamedRelationPhotoWall(wall: wall)
                    } label: {
                        Label(wall.name, systemImage: "photo.on.rectangle")
                            .frame(minHeight: 44)
                    }
                    .accessibilityLabel(wall.name)
                    .accessibilityIdentifier("relation-wall-" + wall.name)
                }
                ForEach(directory.otherPeople) { person in personLink(person, isPrimary: false) }
            }.metaselfRowSurface()
            if let problem {
                Button("重试") { Task { await load() } }
                Text(problem).foregroundStyle(.secondary)
            }
        }.metaselfSurface()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await session.synchronize(); await load() }
    }

    private func personLink(_ person: RelationPersonRecord, isPrimary: Bool) -> some View {
        NavigationLink {
            if isPrimary || session.showsPrivateDetails {
                RelationPersonScreen(person: person, isPrimaryPerson: isPrimary)
            }
        } label: {
            Label(person.name, systemImage: "photo.on.rectangle").frame(minHeight: 44)
        }
        .accessibilityLabel(person.name)
        .accessibilityIdentifier("relation-person-" + person.id)
    }

    private func load() async {
        do {
            let records = try await session.authorized { try await $0.relationPeople(token: $1) }
            try Task.checkCancellation()
            people = records
            problem = nil
        } catch where !Task.isCancelled {
            // The private directory includes local-first XX/YY walls even if
            // the server has never seen them or is currently unreachable.
            if session.showsPrivateDetails {
                people = []
                problem = session.isNetworkAvailable ? appErrorMessage(error) : nil
            } else {
                problem = appErrorMessage(error)
            }
        }
        catch {}
    }
}

private struct NamedRelationPhotoWall: View {
    let wall: RelationDirectory.PhotoWall

    var body: some View {
        let person = wall.person ?? RelationPersonRecord.photoWallPlaceholder(name: wall.name)
        RelationPersonScreen(
            person: person,
            isPrimaryPerson: false,
            // Keep a stable named-wall cache key even after the server has
            // created the corresponding person. This preserves photos added
            // offline before the first successful sync.
            localWallName: wall.name
        )
        .navigationTitle(wall.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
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
        .navigationBarTitleDisplayMode(.inline)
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
