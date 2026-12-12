import Foundation

extension APIClient {
    public func downloadOfflineAttachments(token: String, progress: @Sendable (String) async -> Void) async throws -> Int {
        var failed = 0
        let people = try await relationPeople(token: token)
        for person in people {
            let photos = try await relationPhotos(person.id, token: token)
            for (index, photo) in photos.enumerated() {
                try Task.checkCancellation()
                await progress("\(person.name) 照片 \(index + 1)/\(photos.count)")
                do {
                    _ = try await relationPhotoData(id: photo.id, accessToken: token)
                    if let format = photo.livePhoto {
                        _ = try await relationLivePhotoFiles(id: photo.id, format: format, accessToken: token)
                    }
                }
                catch APIError.server(401, let code, let message, let id) { throw APIError.server(status: 401, code: code, message: message, requestID: id) }
                catch { try Task.checkCancellation(); failed += 1 }
            }
        }
        let body = try await bodyWorkspace(accessToken: token)
        for report in body.exams {
            for image in report.images {
                try Task.checkCancellation()
                await progress("体检图片：" + image.originalName)
                do { _ = try await bodyExamImage(id: image.id, accessToken: token) }
                catch APIError.server(401, let code, let message, let id) { throw APIError.server(status: 401, code: code, message: message, requestID: id) }
                catch { try Task.checkCancellation(); failed += 1 }
            }
        }
        let reimbursements = try await bodyReimbursements(accessToken: token)
        for record in reimbursements {
            for image in record.images {
                try Task.checkCancellation()
                await progress("报销材料 " + record.day)
                do { _ = try await reimbursementImage(image, accessToken: token) }
                catch APIError.server(401, let code, let message, let id) { throw APIError.server(status: 401, code: code, message: message, requestID: id) }
                catch { try Task.checkCancellation(); failed += 1 }
            }
        }
        let work = try await workWorkspace(accessToken: token)
        for credential in work.credentials {
            try Task.checkCancellation()
            await progress("证件：" + credential.name)
            do { _ = try await downloadWorkCredential(credential, accessToken: token) }
            catch APIError.server(401, let code, let message, let id) { throw APIError.server(status: 401, code: code, message: message, requestID: id) }
            catch { try Task.checkCancellation(); failed += 1 }
        }
        let assets = try await workAssets(accessToken: token, refresh: true)
        for item in assets {
            try Task.checkCancellation()
            await progress("工作资产：" + item.originalName)
            do { try await cacheWorkAsset(item, accessToken: token) }
            catch APIError.server(401, let code, let message, let id) { throw APIError.server(status: 401, code: code, message: message, requestID: id) }
            catch { try Task.checkCancellation(); failed += 1 }
        }
        return failed
    }

    /// Only confirmed complete archives are persisted. Each domain commits
    /// independently so one unavailable service does not block the other records.
    public func synchronizeOfflineData(token: String, progress: @Sendable (String) async -> Void) async throws -> [String] {
        guard let offlineStore else { throw OfflineError.unavailable }
        let remote = usingOfflineStore(offlineStore, networkOnly: true)
        var failures: [String] = []
        let jobs: [(String, @Sendable () async throws -> Void)] = [
            ("礼物", {
                if try await remote.familyGiftsAvailable(accessToken: token) {
                    _ = try await remote.familyGifts(accessToken: token, refresh: true)
                }
            }),
            ("想法资产", {
                guard try await remote.ideaAssetsAvailable(accessToken: token) else { return }
                let ideas = try await remote.ideaAssets(accessToken: token, refresh: true)
                for idea in ideas {
                    try Task.checkCancellation()
                    _ = try await remote.ideaImageFile(idea, accessToken: token)
                }
            }),
            ("衣橱", {
                guard try await remote.wardrobeAvailable(accessToken: token) else { return }
                let items = try await remote.wardrobeItems(accessToken: token, refresh: true)
                for item in items {
                    try Task.checkCancellation()
                    _ = try await remote.wardrobeImageFile(item, accessToken: token)
                }
            }),
            ("厨房", { _ = try await remote.kitchenWorkspace(accessToken: token) }),
            ("家务", { _ = try await remote.familyChores(accessToken: token) }),
            ("客服", { _ = try await remote.familySupport(accessToken: token) }),
            ("半存账本", {
                if try await remote.financeLedgerAvailable(accessToken: token) {
                    _ = try await remote.financeLedger(accessToken: token)
                }
            }),
            ("家庭资产", { _ = try await remote.householdAssets(accessToken: token) }),
            ("名言", { _ = try await remote.playQuotes(accessToken: token) }),
            ("好吃的店", { _ = try await remote.playSavedPlaces(.dining, accessToken: token) }),
            ("好玩的地方", { _ = try await remote.playSavedPlaces(.outing, accessToken: token) }),
            ("身体", { _ = try await remote.bodyWorkspace(accessToken: token) }),
            ("报销", { _ = try await remote.bodyReimbursements(accessToken: token) }),
            ("心态", {
                var page = 1
                while true {
                    try Task.checkCancellation()
                    let result = try await remote.mindWorkspace(page: page, accessToken: token)
                    if !result.hasMore { break }; page += 1
                }
            }),
            ("工作与证件照片", {
                let workspace = try await remote.workWorkspace(accessToken: token)
                var hasFailure = false
                for photo in workspace.credentials where photo.isPhoto {
                    try Task.checkCancellation()
                    do { _ = try await remote.downloadWorkCredential(photo, accessToken: token) }
                    catch APIError.server(401, let code, let message, let id) {
                        throw APIError.server(status: 401, code: code, message: message, requestID: id)
                    } catch {
                        try Task.checkCancellation()
                        hasFailure = true
                    }
                }
                if hasFailure { throw OfflineError.unavailable }
            }),
            ("工作资产", { _ = try await remote.workAssets(accessToken: token) }),
            ("财商", {
                var page = 1
                var years: [Int] = []
                while true {
                    try Task.checkCancellation()
                    let result = try await remote.finance(page: page, accessToken: token)
                    years = result.expenses.years.map(\.year)
                    if page >= result.expenses.pageCount { break }; page += 1
                }
                for year in years {
                    var page = 1
                    while true {
                        try Task.checkCancellation()
                        let result = try await remote.finance(year: year, page: page, accessToken: token)
                        if page >= result.expenses.pageCount { break }; page += 1
                    }
                }
            }),
            ("视频目录", {
                var page = 1
                while true {
                    try Task.checkCancellation()
                    let result = try await remote.playVideos(page: page, accessToken: token)
                    if page >= result.totalPages { break }; page += 1
                }
            }),
            ("BC", {
                let people = try await remote.relationPeople(token: token)
                for person in people {
                    try Task.checkCancellation()
                    _ = try await remote.relationPerson(person.id, token: token)
                    _ = try await remote.relationPhotos(person.id, token: token)
                    _ = try await remote.relationAnalysis(person.id, token: token)
                    _ = try await remote.relationReport(person.id, token: token)
                    _ = try await remote.relationPersona(person.id, token: token)
                    if person.archive?.available == true {
                        let archive = try await remote.downloadRelationArchive(person.id, token: token)
                        guard archive.meta.available, archive.nextCursor == nil, archive.messages.count == archive.total else {
                            throw OfflineError.invalidData
                        }
                    }
                }
            }),
        ]
        for (name, job) in jobs {
            try Task.checkCancellation()
            await progress(name)
            do { try await job() }
            catch is CancellationError { throw CancellationError() }
            catch APIError.server(401, _, _, _) { throw APIError.server(status: 401, code: "UNAUTHORIZED", message: "需要重新登录才能同步。", requestID: nil) }
            catch { try Task.checkCancellation(); failures.append(name) }
        }
        if failures.isEmpty { try await offlineStore.markSynced() }
        return failures
    }
}
