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
                        NamedRelationPhotoWall(wall: wall, onOpened: remember)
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

    private func remember(_ person: RelationPersonRecord) {
        guard let current = people, !current.contains(where: { $0.id == person.id }) else { return }
        people = current + [person]
    }

    private func load() async {
        do {
            let records = try await session.authorized { try await $0.relationPeople(token: $1) }
            try Task.checkCancellation()
            people = records
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }
}

private struct NamedRelationPhotoWall: View {
    @Environment(AppSession.self) private var session
    @State private var openedPerson: RelationPersonRecord?
    @State private var opening = false
    @State private var problem: String?
    let wall: RelationDirectory.PhotoWall
    let onOpened: (RelationPersonRecord) -> Void

    var body: some View {
        if session.showsPrivateDetails {
            if let person = openedPerson ?? wall.person {
                RelationPersonScreen(person: person, isPrimaryPerson: false).id(person.id)
            } else {
                Group {
                    if !session.isNetworkAvailable {
                        ContentUnavailableView("请联网开启照片墙", systemImage: "wifi.slash")
                    } else if let problem {
                        ContentUnavailableView {
                            Label("无法打开照片墙", systemImage: "exclamationmark.circle")
                        } description: {
                            Text(problem)
                        } actions: {
                            Button("重试") { Task { await open() } }.disabled(opening)
                        }
                    } else {
                        ProgressView("正在打开照片墙")
                    }
                }
                .navigationTitle(wall.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .tabBar)
                .task(id: session.isNetworkAvailable) { await open() }
            }
        }
    }

    private func open() async {
        guard session.showsPrivateDetails, session.isNetworkAvailable, !opening else { return }
        opening = true
        problem = nil
        defer { opening = false }
        do {
            let person = try await session.authorized { try await $0.openRelationPhotoWall(named: wall.name, token: $1) }
            try Task.checkCancellation()
            guard session.showsPrivateDetails else { return }
            openedPerson = person
            onOpened(person)
        } catch where !Task.isCancelled {
            problem = appErrorMessage(error)
        } catch {}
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
