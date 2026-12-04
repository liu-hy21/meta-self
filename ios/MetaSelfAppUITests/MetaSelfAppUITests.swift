import XCTest

@MainActor
final class MetaSelfAppUITests: XCTestCase {
    private let server = URL(string: "http://127.0.0.1:33403")!

    func testPrivateViewAndContactPhotoWall() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-privacy-qa-ready") else {
            throw XCTSkip("需要独立的隐私视图测试服务。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let password = app.secureTextFields["输入密码"]
        if password.waitForExistence(timeout: 4) {
            enter("dummy-photo-qa", into: password)
            password.typeText("\n")
        }
        tapWhenReady(app.tabBars.buttons["个人"], in: app)

        func back() { app.navigationBars.firstMatch.buttons.firstMatch.tap() }
        func openDefaultBC() {
            tapWhenReady(app.buttons["home-entry-BC"], in: app)
            XCTAssertTrue(app.buttons["relation-photo-add"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["relation-person-ava"].exists)
            XCTAssertFalse(app.buttons["relation-wall-XX"].exists)
            XCTAssertFalse(app.buttons["relation-wall-YY"].exists)
        }
        func openContact(_ id: String) {
            tapWhenReady(app.buttons["home-entry-BC"], in: app)
            XCTAssertTrue(app.buttons["relation-wall-XX"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["relation-wall-YY"].exists)
            tapWhenReady(app.buttons["relation-person-" + id], in: app)
            XCTAssertTrue(app.buttons["relation-photo-add"].waitForExistence(timeout: 10))
        }

        tapWhenReady(app.buttons["home-settings"], in: app)
        tapWhenReady(app.buttons["模型设置"], in: app)
        let privateView = app.buttons["model-private-view"]
        XCTAssertTrue(privateView.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.staticTexts["完整视图"].exists)
        XCTAssertFalse(privateView.isSelected)
        back()
        back()

        let profile = app.buttons["relation-profile-tab"]
        openDefaultBC()
        XCTAssertFalse(app.navigationBars["BC"].exists)
        XCTAssertFalse(app.staticTexts["bc"].exists)
        XCTAssertFalse(profile.exists)
        back()

        setPrivateView(in: app)
        openContact("bc")
        tapWhenReady(profile, in: app)
        XCTAssertTrue(app.buttons["聊天原文"].exists)
        XCTAssertTrue(app.buttons["数据分析"].exists)
        XCTAssertTrue(app.buttons["AI 分析"].exists)
        XCTAssertTrue(app.buttons["角色模拟"].exists)
        XCTAssertFalse(app.navigationBars["BC"].exists)
        back()
        back()

        openContact("ava")
        XCTAssertEqual(app.navigationBars["测试联系人"].exists, true)
        XCTAssertFalse(profile.exists)
        let otherPhoto = app.buttons["relation-featured-photo"]
        tapWhenReady(app.buttons["relation-photo-add"], in: app)
        let photos = app.images.matching(NSPredicate(format: "label MATCHES %@", "(Photo|照片)[,，].*"))
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        let dismissIntro = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close"])).firstMatch
        if dismissIntro.exists && dismissIntro.isHittable { dismissIntro.tap() }
        tapWhenReady(photos.firstMatch, in: app)
        let done = app.buttons.matching(NSPredicate(
            format: "identifier != %@ AND (label IN %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@)",
            "relation-photo-add", ["完成", "确定", "Done"], "添加", "Add"
        )).firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: done)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed, app.debugDescription)
        done.tap()
        tapWhenReady(app.buttons["relation-photo-confirm"], in: app)
        XCTAssertTrue(otherPhoto.waitForExistence(timeout: 12))

        app.terminate()
        app.launch()
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        openDefaultBC()
        XCTAssertFalse(profile.exists)
        back()
        setPrivateView(in: app)
        openContact("ava")
        tapWhenReady(otherPhoto, in: app)
        XCTAssertTrue(app.images["relation-photo-preview"].waitForExistence(timeout: 8))
    }

    func testSharedPhotoViewerGesturesAndSave() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-photo-qa-ready") else {
            throw XCTSkip("需要独立照片测试服务。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let password = app.secureTextFields["输入密码"]
        if password.waitForExistence(timeout: 4) {
            enter("dummy-photo-qa", into: password)
            password.typeText("\n")
        }
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["home-entry-BC"], in: app)
        tapWhenReady(app.buttons["relation-featured-photo"], in: app)

        let image = app.images["relation-photo-preview"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 8))
        func expectZoom(_ expected: String) {
            let predicate = NSPredicate(format: "value == %@", expected)
            let zoom = XCTNSPredicateExpectation(predicate: predicate, object: image)
            XCTAssertEqual(XCTWaiter.wait(for: [zoom], timeout: 5), .completed, app.debugDescription)
        }
        image.doubleTap()
        expectZoom("200%")
        image.doubleTap()
        expectZoom("100%")
        image.pinch(withScale: 2.1, velocity: 1)
        let magnified = NSPredicate { _, _ in
            (Int((image.value as? String ?? "").filter(\.isNumber)) ?? 0) > 100
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: magnified, object: image)], timeout: 6), .completed)
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.47))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.47))
        center.press(forDuration: 0.07, thenDragTo: left)
        XCTAssertEqual(image.label, "第一张照片")
        XCTAssertGreaterThan(Int((image.value as? String ?? "").filter(\.isNumber)) ?? 0, 100)

        let save = app.buttons["photo-viewer-save"]
        image.press(forDuration: 1.2)
        let contextSave = app.buttons.matching(NSPredicate(
            format: "(label == %@ OR label == %@) AND identifier != %@", "保存到相册", "Save to Photos", "photo-viewer-save"
        )).firstMatch
        XCTAssertTrue(contextSave.waitForExistence(timeout: 6), app.debugDescription)
        contextSave.tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if permission.waitForExistence(timeout: 4) {
            let allow = permission.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "好", "Allow", "OK"])).firstMatch
            XCTAssertTrue(allow.exists, permission.debugDescription)
            allow.tap()
        }
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "已保存到相册"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 12), .completed, app.debugDescription)
        image.doubleTap()
        expectZoom("100%")
        image.swipeLeft()
        let next = app.images.matching(NSPredicate(format: "identifier == %@ AND label == %@", "relation-photo-preview", "第二张照片")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertTrue(app.buttons["photo-viewer-save"].firstMatch.isEnabled)
    }

    func testSharedPhotoViewerEntryPoints() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-photo-qa-ready") else {
            throw XCTSkip("需要独立照片测试服务。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let password = app.secureTextFields["输入密码"]
        if password.waitForExistence(timeout: 4) {
            enter("dummy-photo-qa", into: password)
            password.typeText("\n")
        }
        tapWhenReady(app.tabBars.buttons["个人"], in: app)

        func back() { app.navigationBars.firstMatch.buttons.firstMatch.tap() }

        func verifyPreview(imageID: String, saveID: String = "photo-viewer-save") {
            let image = app.images[imageID]
            XCTAssertTrue(image.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertEqual(image.value as? String, "100%")
            XCTAssertTrue(app.buttons[saveID].exists)
            back()
        }

        tapWhenReady(app.buttons["home-entry-工作"], in: app)
        tapWhenReady(app.segmentedControls["work-sections"].buttons["证件"], in: app)
        tapWhenReady(app.buttons["work-credential-photo-wp"], in: app)
        verifyPreview(imageID: "work-credential-photo-preview", saveID: "work-credential-save-to-photos")
        tapWhenReady(app.segmentedControls["work-sections"].buttons["工作资产"], in: app)
        tapWhenReady(app.buttons["work-asset-wa"], in: app)
        tapWhenReady(app.buttons["查看图片"], in: app)
        verifyPreview(imageID: "work-asset-full-photo")
        back()
        back()

        tapWhenReady(app.buttons["home-entry-身体"], in: app)
        tapWhenReady(app.buttons["身体记录"], in: app)
        tapWhenReady(app.segmentedControls["body-record-sections"].buttons["看病"], in: app)
        tapWhenReady(app.buttons["body-reimbursement-entry"], in: app)
        tapWhenReady(app.buttons["body-reimbursement-record-bill"], in: app)
        tapWhenReady(app.buttons["body-reimbursement-photo-bp"], in: app)
        verifyPreview(imageID: "body-reimbursement-full-photo")
        back()
        back()
        back()

        let report = app.buttons.containing(.staticText, identifier: "2026-12-04").firstMatch
        tapWhenReady(report, in: app)
        tapWhenReady(app.buttons["体检样本.png"], in: app)
        verifyPreview(imageID: "body-exam-full-photo")
    }

    func testBCPhotoWallImportAndOfflinePreview() throws {
        guard let password = try? String(contentsOfFile: "/tmp/metaself-bc-qa-password", encoding: .utf8) else {
            throw XCTSkip("需要 BC 隔离测试账号和模拟器相册样本。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }

        func openPerson() {
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            tapWhenReady(app.buttons["home-entry-BC"], in: app)
            let add = app.buttons["relation-photo-add"]
            if !add.waitForExistence(timeout: 5) {
                let person = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "relation-person-")).firstMatch
                tapWhenReady(person, in: app)
            }
        }

        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        openPerson()
        capture("BC person entry")
        let upload = app.buttons["relation-photo-add"]
        XCTAssertTrue(upload.waitForExistence(timeout: 8), app.debugDescription)
        let featured = app.buttons["relation-featured-photo"]
        XCTAssertTrue(featured.waitForExistence(timeout: 8))
        capture("BC photo wall")

        XCTAssertFalse(app.buttons["relation-profile-tab"].exists)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openPerson()
        tapWhenReady(upload, in: app)
        let assets = app.images.matching(NSPredicate(format: "label MATCHES %@", "(Photo|照片)[,，].*"))
        XCTAssertTrue(assets.firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        let dismissIntro = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close"])).firstMatch
        if dismissIntro.exists && dismissIntro.isHittable { dismissIntro.tap() }
        tapWhenReady(assets.element(boundBy: 0), in: app)
        tapWhenReady(assets.element(boundBy: 1), in: app)
        let done = app.buttons.matching(NSPredicate(
            format: "identifier != %@ AND (label IN %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@)",
            "relation-photo-add", ["完成", "确定", "Done"], "添加", "Add"
        )).firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: done)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed, app.debugDescription)
        done.tap()
        let review = app.navigationBars["添加照片"]
        XCTAssertTrue(review.waitForExistence(timeout: 12))
        let receipt = "BC " + UUID().uuidString.prefix(8)
        let caption = app.descendants(matching: .any)["relation-photo-caption"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        enter(receipt, into: caption)
        capture("BC batch photo review")
        tapWhenReady(app.buttons["relation-photo-confirm"], in: app)
        XCTAssertTrue(review.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["2 张等待上传"].waitForExistence(timeout: 8))
        tapWhenReady(featured, in: app)
        XCTAssertTrue(app.images["relation-photo-preview"].waitForExistence(timeout: 8))
        tapWhenReady(app.buttons["关闭"], in: app)

        app.terminate()
        app.launch()
        openPerson()
        XCTAssertTrue(app.staticTexts["2 张等待上传"].waitForExistence(timeout: 8))
        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openPerson()
        XCTAssertTrue(app.staticTexts["2 张等待上传"].waitForNonExistence(timeout: 20))
        let uploaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", receipt), object: featured)
        XCTAssertEqual(XCTWaiter.wait(for: [uploaded], timeout: 10), .completed)
        tapWhenReady(featured, in: app)
        XCTAssertTrue(app.images["relation-photo-preview"].waitForExistence(timeout: 8))
        capture("BC synced photo preview")
    }

    func testHouseholdAssetsMapAndOfflineEdit() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-household-assets-qa") else {
            throw XCTSkip("需要家庭资产隔离测试账号。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()

        func openMap() {
            XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["家庭"], in: app)
            tapWhenReady(app.buttons["home-entry-家庭资产"], in: app)
            XCTAssertTrue(app.navigationBars["家庭资产"].waitForExistence(timeout: 8))
        }
        func capture(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            self.add(image)
        }

        openMap()
        let laptop = app.buttons["笔记本电脑"]
        let camera = app.buttons["相机"]
        XCTAssertTrue(laptop.waitForExistence(timeout: 10))
        XCTAssertTrue(camera.exists)
        XCTAssertGreaterThan(laptop.frame.width * laptop.frame.height, camera.frame.width * camera.frame.height)
        capture("Household asset map")
        tapWhenReady(app.buttons["下一组"], in: app)
        XCTAssertTrue(app.buttons["钥匙扣"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openMap()
        let name = "Asset " + UUID().uuidString.prefix(4)
        tapWhenReady(app.buttons["household-asset-add"], in: app)
        let add = app.navigationBars["添加资产"]
        enter(name, into: app.textFields["household-asset-name"])
        enter("8200.50", into: app.textFields["household-asset-value"])
        tapWhenReady(add.buttons["保存"], in: app)
        let created = app.buttons[name]
        XCTAssertTrue(created.waitForExistence(timeout: 8))
        tapWhenReady(created, in: app)
        let edit = app.navigationBars["编辑资产"]
        enter("13900.25", into: app.textFields["household-asset-value"])
        tapWhenReady(edit.buttons["保存"], in: app)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 8))

        app.terminate()
        app.launch()
        openMap()
        XCTAssertTrue(created.waitForExistence(timeout: 8))
        XCTAssertTrue((created.value as? String ?? "").contains("13,900.25"))
        capture("Updated valuation")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openMap()
        XCTAssertTrue(created.waitForExistence(timeout: 8))
    }

    func testBodyReimbursementUploadAndOfflineView() throws {
        guard let password = try? String(contentsOfFile: "/tmp/metaself-reimbursement-qa-password", encoding: .utf8) else {
            throw XCTSkip("需要报销隔离测试账号和测试照片。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }
        func openReimbursements() {
            XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            tapWhenReady(app.buttons["home-entry-身体"], in: app)
            tapWhenReady(app.buttons["身体记录"], in: app)
            tapWhenReady(app.segmentedControls["body-record-sections"].buttons["看病"], in: app)
            tapWhenReady(app.buttons["body-reimbursement-entry"], in: app)
            XCTAssertTrue(app.navigationBars["报销"].waitForExistence(timeout: 8))
        }
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
        openReimbursements()
        tapWhenReady(app.buttons["body-reimbursement-add"], in: app)
        let form = app.navigationBars["新增报销"]
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["body-reimbursement-date"].firstMatch.exists)
        capture("Reimbursement form")
        for category in ["INVOICE", "MEDICAL_RECORD", "EXPENSE_LIST"] {
            tapWhenReady(app.buttons["body-reimbursement-picker-" + category], in: app)
            let photo = app.descendants(matching: .any).matching(NSPredicate(
                format: "label MATCHES %@", "(Photo|照片)[,，].*"
            )).firstMatch
            tapWhenReady(photo, in: app)
            let done = app.buttons.matching(NSPredicate(
                format: "label == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@", "完成", "添加", "Add"
            )).firstMatch
            tapWhenReady(done, in: app)
        }
        tapWhenReady(form.buttons["保存"], in: app)
        XCTAssertTrue(form.waitForNonExistence(timeout: 25))
        let record = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "body-reimbursement-record-"
        )).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        capture("Saved reimbursement")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openReimbursements()
        tapWhenReady(record, in: app)
        XCTAssertTrue(app.staticTexts["body-reimbursement-detail-date"].waitForExistence(timeout: 8))
        for label in ["电子发票", "病历", "费用清单"] {
            for _ in 0..<5 where !app.staticTexts[label].exists { app.swipeUp() }
            XCTAssertTrue(app.staticTexts[label].exists)
        }
        capture("Reimbursement material groups")
        let photo = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "body-reimbursement-photo-"
        )).firstMatch
        for _ in 0..<5 where !photo.isHittable { app.swipeDown() }
        tapWhenReady(photo, in: app)
        XCTAssertTrue(app.images["body-reimbursement-full-photo"].waitForExistence(timeout: 10))
    }

    func testPlayQuotesGroupsAndOfflineAdd() throws {
        guard let password = try? String(contentsOfFile: "/tmp/metaself-quotes-qa-password", encoding: .utf8) else {
            throw XCTSkip("需要名言隔离测试账号。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }

        func openQuotes() {
            XCTAssertTrue(app.tabBars.buttons["玩转"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["玩转"], in: app)
            if !app.navigationBars["名言"].exists {
                tapWhenReady(app.buttons["home-entry-名言"], in: app)
            }
        }
        func addQuote(_ text: String, author: String? = nil) {
            tapWhenReady(app.buttons["play-quote-add"], in: app)
            let composer = app.navigationBars["新增名言"]
            XCTAssertTrue(composer.waitForExistence(timeout: 5))
            let input = app.descendants(matching: .any)["play-quote-text"].firstMatch
            enter(text, into: input)
            let authorField = app.textFields["play-quote-author"]
            if let author {
                enter(author, into: authorField)
            } else {
                XCTAssertFalse(authorField.exists)
            }
            tapWhenReady(composer.buttons["保存"], in: app)
            XCTAssertTrue(composer.waitForNonExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
        }
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let suffix = UUID().uuidString.prefix(4)
        let fixed = "Read and reflect \(suffix)."
        let other = "Save a thought offline \(suffix)."
        openQuotes()
        XCTAssertTrue(app.buttons["play-quote-group-WANG_CHUAN"].label.contains("硅谷王川"))
        XCTAssertTrue(app.buttons["play-quote-group-OTHER"].exists)
        addQuote(fixed)
        capture("Fixed author quotes")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openQuotes()
        XCTAssertTrue(app.staticTexts[fixed].waitForExistence(timeout: 8))
        tapWhenReady(app.buttons["play-quote-group-OTHER"], in: app)
        XCTAssertFalse(app.staticTexts[fixed].exists)
        addQuote(other, author: "Sample Author")
        capture("Other quotes")
        tapWhenReady(app.staticTexts[other], in: app)
        XCTAssertTrue(app.staticTexts["play-quote-detail-text"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Sample Author"].exists)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openQuotes()
        tapWhenReady(app.buttons["play-quote-group-OTHER"], in: app)
        XCTAssertTrue(app.staticTexts[other].waitForExistence(timeout: 8))
    }

    func testWorkAssetsNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            guard let password = try? String(contentsOfFile: "/tmp/metaself-work-qa-password", encoding: .utf8) else {
                throw XCTSkip("需要已登录的测试账号。")
            }
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }
        XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 18))
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        if !app.navigationBars["工作"].exists {
            tapWhenReady(app.buttons["home-entry-工作"], in: app)
        }
        let sections = app.segmentedControls["work-sections"]
        XCTAssertEqual(sections.buttons.count, 3)
        XCTAssertFalse(sections.buttons["日志"].exists)
        tapWhenReady(sections.buttons["档案"], in: app)
        XCTAssertTrue(app.buttons["编辑公司"].waitForExistence(timeout: 8))
        let profile = XCTAttachment(screenshot: app.screenshot())
        profile.name = "Work profile"
        profile.lifetime = .keepAlways
        add(profile)
        tapWhenReady(sections.buttons["证件"], in: app)
        XCTAssertTrue(app.buttons["添加证件"].waitForExistence(timeout: 5))
        tapWhenReady(sections.buttons["工作资产"], in: app)
        XCTAssertTrue(app.buttons["work-assets-upload"].waitForExistence(timeout: 15))
        let overview = XCTAttachment(screenshot: app.screenshot())
        overview.name = "Work assets"
        overview.lifetime = .keepAlways
        add(overview)
        tapWhenReady(app.buttons["work-assets-upload"], in: app)
        XCTAssertTrue(app.buttons["work-assets-picker"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["关闭"], in: app)

        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "work-asset-")).firstMatch
        tapWhenReady(entry, in: app)
        XCTAssertTrue(app.navigationBars["文件详情"].waitForExistence(timeout: 5))
        let download = app.buttons["下载到手机"]
        if download.exists { tapWhenReady(download, in: app) }
        XCTAssertTrue(app.buttons["共享或另存"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["已存到本机，可离线打开"].exists)
        app.navigationBars["文件详情"].buttons.firstMatch.tap()
        app.navigationBars["工作"].buttons.firstMatch.tap()
    }

    func testWorkCredentialImports() throws {
        guard let password = try? String(contentsOfFile: "/tmp/metaself-credential-qa-password", encoding: .utf8) else {
            throw XCTSkip("需要隔离账号及文件和照片测试样本。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }
        func openCredentials() {
            XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            if !app.navigationBars["工作"].exists {
                tapWhenReady(app.buttons["home-entry-工作"], in: app)
            }
            tapWhenReady(app.segmentedControls["work-sections"].buttons["证件"], in: app)
        }
        openCredentials()

        let suffix = UUID().uuidString.prefix(4)
        for (picker, title) in [("work-credential-files", "Imported PDF"), ("work-credential-photos", "Archived photo")] {
            let name = "\(title) \(suffix)"
            let addCredential = app.buttons["添加证件"]
            for _ in 0..<5 where !addCredential.isHittable { app.swipeDown() }
            tapWhenReady(addCredential, in: app)
            let form = app.navigationBars["添加证件"]
            XCTAssertTrue(form.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["work-credential-files"].exists)
            XCTAssertTrue(app.buttons["work-credential-photos"].exists)
            tapWhenReady(app.buttons[picker], in: app)
            if picker == "work-credential-files" {
                let document = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Credential Fixture")).firstMatch
                if !document.waitForExistence(timeout: 4) {
                    let browse = app.buttons.matching(NSPredicate(format: "label IN %@", ["浏览", "Browse"])).firstMatch
                    if browse.isHittable { browse.tap() }
                    if !document.waitForExistence(timeout: 3) {
                        let local = app.descendants(matching: .any).matching(NSPredicate(
                            format: "label IN %@", ["我的iPhone", "我的 iPhone", "On My iPhone"]
                        )).firstMatch
                        tapWhenReady(local, in: app)
                    }
                }
                tapWhenReady(document, in: app)
            } else {
                let photo = app.descendants(matching: .any).matching(NSPredicate(
                    format: "label MATCHES %@", "(Photo|照片)[,，].*"
                )).firstMatch
                tapWhenReady(photo, in: app)
            }
            let attachment = app.descendants(matching: .any).matching(identifier: "work-credential-attachment").firstMatch
            XCTAssertTrue(attachment.waitForExistence(timeout: 12))
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Credential attachment"
            capture.lifetime = .keepAlways
            add(capture)
            enter(name, into: app.textFields["名称"])
            tapWhenReady(form.buttons["保存"], in: app)
            XCTAssertTrue(form.waitForNonExistence(timeout: 15))
            if picker == "work-credential-photos" {
                app.terminate()
                app.launchArguments = ["-metaself.offlineMode", "YES"]
                app.launch()
                openCredentials()
            }
            let saved = picker == "work-credential-photos" ? app.buttons[name].firstMatch : app.staticTexts[name].firstMatch
            tapWhenReady(saved, in: app)
            let detail = app.navigationBars[name]
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            if picker == "work-credential-photos" {
                XCTAssertTrue(app.images["work-credential-photo-preview"].waitForExistence(timeout: 12))
            } else {
                tapWhenReady(app.buttons["下载文件"], in: app)
                XCTAssertTrue(app.buttons["预览文件"].waitForExistence(timeout: 12))
            }
            detail.buttons.firstMatch.tap()
        }
    }

    func testWorkCredentialPhotoGalleryAndAlbumSave() throws {
        guard let password = try? String(contentsOfFile: "/tmp/metaself-credential-qa-password", encoding: .utf8) else {
            throw XCTSkip("需要含照片和文件的隔离测试账号。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }
        func openCredentials() {
            XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            if !app.navigationBars["工作"].exists {
                tapWhenReady(app.buttons["home-entry-工作"], in: app)
            }
            tapWhenReady(app.segmentedControls["work-sections"].buttons["证件"], in: app)
        }
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }

        openCredentials()
        let photo = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "work-credential-photo-", "Imported photo"
        )).firstMatch
        let document = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "work-credential-file-"
        )).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["照片"].exists)
        capture("Separate credential gallery and files")

        for _ in 0..<5 where !document.isHittable { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["文件"].exists)
        tapWhenReady(document, in: app)
        XCTAssertTrue(app.staticTexts["文件名"].waitForExistence(timeout: 5))
        app.navigationBars.firstMatch.buttons.firstMatch.tap()

        for _ in 0..<5 where !photo.isHittable { app.swipeDown() }
        tapWhenReady(photo, in: app)
        let preview = app.images["work-credential-photo-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["文件名"].exists)
        capture("Credential photo preview")
        let save = app.buttons["work-credential-save-to-photos"]
        tapWhenReady(save, in: app)

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            let allow = permission.buttons.matching(NSPredicate(
                format: "label IN %@", ["允许", "好", "Allow", "OK"]
            )).firstMatch
            XCTAssertTrue(allow.exists)
            allow.tap()
        }
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "已保存到相册"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 12), .completed, app.debugDescription)
        XCTAssertFalse(save.isEnabled)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openCredentials()
        tapWhenReady(photo, in: app)
        XCTAssertTrue(preview.waitForExistence(timeout: 12))
    }

    func testSupportDirectoryAndOfflineAccess() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-metaself.offlineMode", "NO"]
        app.launch()
        let passwordField = app.secureTextFields["输入密码"]
        if passwordField.waitForExistence(timeout: 4) {
            guard let password = try? String(contentsOfFile: "/tmp/metaself-work-qa-password", encoding: .utf8) else {
                throw XCTSkip("需要已登录的测试账号。")
            }
            enter(password, into: passwordField)
            passwordField.typeText("\n")
        }
        func openSupport() {
            XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 18))
            tapWhenReady(app.tabBars.buttons["家庭"], in: app)
            if !app.navigationBars["客服"].exists {
                tapWhenReady(app.buttons["home-entry-客服"], in: app)
            }
        }
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }

        openSupport()
        XCTAssertTrue(app.staticTexts["设备档案"].waitForExistence(timeout: 15))
        capture("Support directory")
        tapWhenReady(app.buttons["support-add"], in: app)
        XCTAssertTrue(app.navigationBars["新增设备"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)

        let search = app.textFields["support-search"]
        tapWhenReady(search, in: app)
        search.typeText("not-a-real-device")
        XCTAssertTrue(app.staticTexts["没有匹配的设备"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["清空搜索"], in: app)
        search.typeText("support@example.test\n")
        let device = app.buttons["support-device-qa-washer"]
        tapWhenReady(device, in: app)
        XCTAssertTrue(app.navigationBars["设备详情"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["support-contact-text"].label.contains("support@example.test"))
        capture("Support device detail")
        tapWhenReady(app.buttons["support-copy"], in: app)
        XCTAssertTrue(app.buttons["support-copy"].label.contains("已复制"))
        tapWhenReady(app.buttons["support-edit"], in: app)
        XCTAssertTrue(app.navigationBars["编辑设备"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openSupport()
        XCTAssertTrue(app.staticTexts["离线 · 显示本机设备档案"].waitForExistence(timeout: 8))
        tapWhenReady(device, in: app)
        XCTAssertTrue(app.staticTexts["support-contact-text"].label.contains("support@example.test"))
    }

    func testChoresWorkspaceNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        if !app.navigationBars["家务"].exists {
            tapWhenReady(app.buttons["home-entry-家务"], in: app)
        }
        XCTAssertTrue(app.staticTexts["本周家务"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["family-chores-board"].exists)
        XCTAssertFalse(app.buttons["family-chores-record"].exists)
        let overview = XCTAttachment(screenshot: app.screenshot())
        overview.name = "Chores workspace"
        overview.lifetime = .keepAlways
        add(overview)

        tapWhenReady(app.buttons["chores-add"], in: app)
        XCTAssertTrue(app.navigationBars["新增家务"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)

        let weeklyRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chores-edit-")).firstMatch
        if weeklyRow.exists {
            let completion = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chores-completion-")).firstMatch
            XCTAssertTrue(completion.exists)
            XCTAssertTrue(completion.label.hasPrefix("标记完成 "))
            tapWhenReady(weeklyRow, in: app)
            XCTAssertTrue(app.navigationBars["编辑家务"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "family-chore-text").firstMatch.exists)
            tapWhenReady(app.buttons["取消"], in: app)
        }

        for (id, title, cadence) in [("DAILY", "日常家务", "日常"), ("MONTHLY", "每月家务", "每月")] {
            tapWhenReady(app.buttons["chores-cadence-" + id], in: app)
            let nav = app.navigationBars[title]
            XCTAssertTrue(nav.waitForExistence(timeout: 5))
            tapWhenReady(app.buttons["chores-cadence-add"], in: app)
            XCTAssertTrue(app.navigationBars["新增家务"].waitForExistence(timeout: 5))
            let picker = app.descendants(matching: .any).matching(identifier: "family-chore-cadence").firstMatch
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            XCTAssertTrue([picker.label, picker.value as? String ?? ""].contains { $0.contains(cadence) })
            tapWhenReady(app.buttons["取消"], in: app)
            nav.buttons.firstMatch.tap()
        }
        app.navigationBars["家务"].buttons.firstMatch.tap()
    }

    func testKitchenWorkspaceNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        if !app.navigationBars["厨房"].exists {
            tapWhenReady(app.buttons["home-entry-厨房"], in: app)
        }
        XCTAssertTrue(app.buttons["kitchen-kind-dish"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["kitchen-board-mode"].exists)
        XCTAssertFalse(app.buttons["kitchen-record-mode"].exists)
        let dashboard = XCTAttachment(screenshot: app.screenshot())
        dashboard.name = "Kitchen dashboard"
        dashboard.lifetime = .keepAlways
        add(dashboard)

        tapWhenReady(app.buttons["kitchen-difficulty-LOW"], in: app)
        XCTAssertTrue(app.navigationBars["菜谱"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["kitchen-filter"].label.contains("难度低"))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "kitchen-entry-")).firstMatch
        tapWhenReady(row, in: app)
        XCTAssertTrue(app.staticTexts["原材料"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["烹饪流程"].exists)
        let recipe = XCTAttachment(screenshot: app.screenshot())
        recipe.name = "Kitchen recipe"
        recipe.lifetime = .keepAlways
        add(recipe)
        tapWhenReady(app.buttons["kitchen-edit-entry"], in: app)
        XCTAssertTrue(app.navigationBars["编辑"].waitForExistence(timeout: 5))
        let editedName = app.textFields["kitchen-name"].value as? String
        XCTAssertFalse(editedName?.isEmpty ?? true)
        tapWhenReady(app.buttons["取消"], in: app)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("ms-kitchen-no-match")
        XCTAssertTrue(app.staticTexts["没有匹配结果"].waitForExistence(timeout: 5))
        let cancelSearch = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close", "取消", "Cancel"])).firstMatch
        if cancelSearch.isHittable { cancelSearch.tap() }
        tapWhenReady(app.navigationBars["菜谱"].buttons["BackButton"], in: app)

        tapWhenReady(app.buttons["kitchen-kind-vegetable"], in: app)
        XCTAssertTrue(app.navigationBars["蔬菜"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["kitchen-catalog-add"], in: app)
        XCTAssertTrue(app.navigationBars["新增"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        app.navigationBars["蔬菜"].buttons.firstMatch.tap()
        tapWhenReady(app.buttons["kitchen-cadence-WEEKLY"], in: app)
        XCTAssertTrue(app.navigationBars["厨房清洁"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["kitchen-catalog-add"], in: app)
        XCTAssertTrue(app.navigationBars["新增"].waitForExistence(timeout: 5))
        let cadence = app.descendants(matching: .any).matching(identifier: "kitchen-editor-choice").firstMatch
        XCTAssertTrue(cadence.waitForExistence(timeout: 5))
        XCTAssertTrue([cadence.label, cadence.value as? String ?? ""].contains { $0.contains("每周") })
        tapWhenReady(app.buttons["取消"], in: app)
        app.navigationBars["厨房清洁"].buttons.firstMatch.tap()
        app.navigationBars["厨房"].buttons.firstMatch.tap()
    }

    func testBodyDashboardNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        if !app.navigationBars["身体"].exists {
            tapWhenReady(app.buttons["home-entry-身体"], in: app)
        }
        XCTAssertTrue(app.buttons["身体记录"].waitForExistence(timeout: 8))
        let overview = XCTAttachment(screenshot: app.screenshot())
        overview.name = "Body overview"
        overview.lifetime = .keepAlways
        add(overview)
        tapWhenReady(app.buttons["身体记录"], in: app)
        XCTAssertTrue(app.navigationBars["身体记录"].waitForExistence(timeout: 5))
        let records = app.segmentedControls["body-record-sections"]
        XCTAssertTrue(app.textFields["体重（kg）"].waitForExistence(timeout: 5))
        tapWhenReady(records.buttons["身体测量"], in: app)
        tapWhenReady(app.buttons["记一条身体测量"], in: app)
        XCTAssertTrue(app.navigationBars["身体测量"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        tapWhenReady(records.buttons["看病"], in: app)
        let visitTab = XCTAttachment(screenshot: app.screenshot())
        visitTab.name = "Body records medical"
        visitTab.lifetime = .keepAlways
        add(visitTab)
        tapWhenReady(app.buttons["记一条看病"], in: app)
        XCTAssertTrue(app.navigationBars["看病记录"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        let recentVisit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "body-visit-")).firstMatch
        if recentVisit.exists {
            tapWhenReady(recentVisit, in: app)
            XCTAssertTrue(app.navigationBars["看病记录"].waitForExistence(timeout: 5))
            app.navigationBars["看病记录"].buttons.firstMatch.tap()
        }
        app.navigationBars["身体记录"].buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["记一条身体测量"].exists)
        XCTAssertFalse(app.buttons["记一条看病"].exists)

        let sleep = app.buttons["记一条睡眠"]
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        for _ in 0..<6 where !sleep.isHittable { from.press(forDuration: 0.04, thenDragTo: to) }
        let history = XCTAttachment(screenshot: app.screenshot())
        history.name = "Body sleep"
        history.lifetime = .keepAlways
        add(history)
        tapWhenReady(sleep, in: app)
        XCTAssertTrue(app.navigationBars["记录睡眠"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)

        tapWhenReady(app.buttons["上传报告"], in: app)
        XCTAssertTrue(app.navigationBars["上传体检报告"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        tapWhenReady(app.buttons["基本信息与饮食习惯"], in: app)
        XCTAssertTrue(app.navigationBars["健康档案"].waitForExistence(timeout: 5))
        app.navigationBars["健康档案"].buttons.firstMatch.tap()
        app.navigationBars["身体"].buttons.firstMatch.tap()
    }

    func testFinanceRegionalAssets() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["玩转"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        if !app.navigationBars["财商"].exists {
            tapWhenReady(app.buttons["home-entry-财商"], in: app)
        }
        let show = app.buttons["显示资产金额"]
        if show.exists { show.tap() }
        let overseas = app.buttons["finance-region-overseas"]
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.36))
        for _ in 0..<8 where !overseas.isHittable { from.press(forDuration: 0.04, thenDragTo: to) }
        XCTAssertTrue(overseas.isHittable)
        let summary = XCTAttachment(screenshot: app.screenshot())
        summary.name = "Finance regional summary"
        summary.lifetime = .keepAlways
        add(summary)

        for (id, title) in [("overseas", "海外资产"), ("domestic", "国内资产")] {
            tapWhenReady(app.buttons["finance-region-" + id], in: app)
            let nav = app.navigationBars[title]
            XCTAssertTrue(nav.waitForExistence(timeout: 5))
            let holding = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "finance-holding-")).firstMatch
            if holding.exists {
                tapWhenReady(holding, in: app)
                XCTAssertTrue(app.staticTexts["人民币金额"].waitForExistence(timeout: 5))
                app.navigationBars.firstMatch.buttons.firstMatch.tap()
            }
            nav.buttons.firstMatch.tap()
        }

        tapWhenReady(app.buttons["隐藏资产金额"], in: app)
        XCTAssertTrue(overseas.label.contains("金额已隐藏"))
        XCTAssertFalse(overseas.label.contains("%"))
        tapWhenReady(overseas, in: app)
        XCTAssertTrue(app.navigationBars["海外资产"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["金额已隐藏"].exists || app.staticTexts["••••"].exists)
        app.navigationBars["海外资产"].buttons.firstMatch.tap()
        tapWhenReady(show, in: app)
    }

    func testFinancePresentation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["玩转"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        if !app.navigationBars["财商"].exists {
            tapWhenReady(app.buttons["home-entry-财商"], in: app)
        }
        XCTAssertTrue(app.navigationBars["财商"].waitForExistence(timeout: 8))
        for _ in 0..<8 where !app.buttons["更新资产"].isHittable { app.swipeDown() }
        let show = app.buttons["显示资产金额"]
        if show.exists { show.tap() }
        XCTAssertTrue(app.buttons["更新资产"].waitForExistence(timeout: 8))
        let top = XCTAttachment(screenshot: app.screenshot())
        top.name = "Finance top"; top.lifetime = .keepAlways; add(top)
        app.swipeUp()
        let details = XCTAttachment(screenshot: app.screenshot())
        details.name = "Finance detail"; details.lifetime = .keepAlways; add(details)
        let total = app.descendants(matching: .any).matching(identifier: "finance-total").firstMatch
        for _ in 0..<6 where !total.isHittable { app.swipeDown() }
        let displayed = total.label
        // Text accessibility bounds follow the visible glyphs. Measure the following controls instead.
        let rangesY = app.buttons["资产趋势 30天"].frame.minY
        tapWhenReady(app.buttons["隐藏资产金额"], in: app)
        XCTAssertTrue(app.buttons["显示资产金额"].waitForExistence(timeout: 3))
        XCTAssertEqual(total.label, "资产金额已隐藏")
        XCTAssertEqual(app.buttons["资产趋势 30天"].frame.minY, rangesY, accuracy: 2)
        XCTAssertFalse(app.debugDescription.contains(displayed), "隐藏状态不能向辅助功能暴露原总资产。")
        let privacy = XCTAttachment(screenshot: app.screenshot())
        privacy.name = "Finance privacy"; privacy.lifetime = .keepAlways; add(privacy)
        for _ in 0..<6 where !app.segmentedControls["finance-sections"].isHittable { app.swipeDown() }
        tapWhenReady(app.segmentedControls["finance-sections"].buttons["计划"], in: app)
        tapWhenReady(app.buttons["QQQ 买入计划"], in: app)
        XCTAssertTrue(app.navigationBars["QQQ 买入计划"].waitForExistence(timeout: 5))
        app.navigationBars["QQQ 买入计划"].buttons.firstMatch.tap()
        let plans = XCTAttachment(screenshot: app.screenshot())
        plans.name = "Finance plans"; plans.lifetime = .keepAlways; add(plans)
        tapWhenReady(app.segmentedControls["finance-sections"].buttons["消费"], in: app)
        XCTAssertTrue(app.buttons["新增大额消费"].waitForExistence(timeout: 5))
        let expenses = XCTAttachment(screenshot: app.screenshot())
        expenses.name = "Finance expenses"; expenses.lifetime = .keepAlways; add(expenses)
        tapWhenReady(app.buttons["新增大额消费"], in: app)
        XCTAssertTrue(app.navigationBars["新增大额消费"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        tapWhenReady(app.segmentedControls["finance-sections"].buttons["资产"], in: app)
        tapWhenReady(app.buttons["显示资产金额"], in: app)
        tapWhenReady(app.buttons["更新资产"], in: app)
        XCTAssertTrue(app.navigationBars["更新资产"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
    }

    func testOfflineReadOnlyWalkthrough() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        if app.secureTextFields["输入密码"].waitForExistence(timeout: 3) {
            let file = "/tmp/metaself-ios-ui-password"
            guard let password = try? String(contentsOfFile: file, encoding: .utf8), !password.isEmpty else {
                throw XCTSkip("首次登录需要本机临时测试凭据文件。")
            }
            enter(password, into: app.secureTextFields["输入密码"])
            tapWhenReady(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "登录")).firstMatch, in: app)
        }
        XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 20))
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["home-settings"], in: app)
        tapWhenReady(app.buttons["离线与同步"], in: app)
        let toggle = app.switches["仅使用本机数据"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.value as? String == "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            let online = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: toggle)
            XCTAssertEqual(XCTWaiter.wait(for: [online], timeout: 5), .completed)
        }
        XCTAssertTrue(app.staticTexts["上次完整下载"].waitForExistence(timeout: 90), app.debugDescription)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let offlineEnabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [offlineEnabled], timeout: 5), .completed, app.debugDescription)
        let settingsShot = XCTAttachment(screenshot: app.screenshot())
        settingsShot.name = "Offline settings after complete download"
        settingsShot.lifetime = .keepAlways
        add(settingsShot)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 10))
        for (section, entries) in [
            ("家庭", [("厨房", "厨房"), ("家务", "家务"), ("客服", "客服")]),
            ("玩转", [("财商", "财商"), ("视频", "视频")]),
            ("个人", [("身体", "身体"), ("心态", "心态"), ("工作", "工作"), ("BC", "BC")])
        ] {
            tapWhenReady(app.tabBars.buttons[section], in: app)
            for (entry, title) in entries {
                tapWhenReady(app.buttons["home-entry-" + entry], in: app)
                let bar = entry == "BC" ? app.navigationBars.firstMatch : app.navigationBars[title]
                XCTAssertTrue(bar.waitForExistence(timeout: 8))
                XCTAssertFalse(app.staticTexts["这份数据还没有下载到手机，请联网同步一次。"].exists)
                bar.buttons.firstMatch.tap()
            }
        }
        setPrivateView(in: app)
        tapWhenReady(app.buttons["home-entry-BC"], in: app)
        let person = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "relation-person-")).firstMatch
        if person.exists { tapWhenReady(person, in: app) }
        tapWhenReady(app.buttons["relation-profile-tab"], in: app)
        tapWhenReady(app.buttons["聊天原文"], in: app)
        let total = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "共 ", " 条")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(total.label.filter(\.isNumber), "11114")
        tapWhenReady(app.buttons["筛选聊天记录"], in: app)
        enter("msg-011114", into: app.textFields["搜索聊天内容"])
        tapWhenReady(app.buttons["应用筛选"], in: app)
        XCTAssertTrue(app.staticTexts["共 1 条"].waitForExistence(timeout: 5))
        let chat = XCTAttachment(screenshot: app.screenshot())
        chat.name = "Offline BC search across complete archive"
        chat.lifetime = .keepAlways
        add(chat)
        // Restore the simulator's normal mode after the read-only check.
        app.terminate(); app.launch()
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["home-settings"], in: app)
        tapWhenReady(app.buttons["离线与同步"], in: app)
        app.switches["仅使用本机数据"].coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let onlineAgain = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: app.switches["仅使用本机数据"])
        XCTAssertEqual(XCTWaiter.wait(for: [onlineAgain], timeout: 5), .completed)
    }

    /// Read-only coverage for the three launchpads; requires an existing signed-in simulator.
    func testHomeLaunchpadWalkthrough() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 10), "需要已登录的模拟器。")
        XCTAssertEqual(app.tabBars.buttons.count, 3)
        let sections = [
            ("家庭", [("厨房", "厨房"), ("家务", "家务"), ("客服", "客服")]),
            ("玩转", [("财商", "财商"), ("视频", "视频"), ("英语", "旅行场景口语")]),
            ("个人", [("身体", "身体"), ("心态", "心态"), ("工作", "工作"), ("BC", "BC")])
        ]
        for (section, entries) in sections {
            tapWhenReady(app.tabBars.buttons[section], in: app)
            XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["home-entry-玩商"].exists)
            XCTAssertFalse(app.buttons["懒人世界"].exists)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Launchpad-" + section
            capture.lifetime = .keepAlways
            add(capture)
            for (entry, destination) in entries {
                let link = app.buttons["home-entry-" + entry]
                tapWhenReady(link, in: app)
                XCTAssertTrue(app.navigationBars[destination].waitForExistence(timeout: 8))
                if ["厨房", "财商", "身体"].contains(entry) {
                    let detail = XCTAttachment(screenshot: app.screenshot())
                    detail.name = "Launchpad-destination-" + entry
                    detail.lifetime = .keepAlways
                    add(detail)
                }
                app.navigationBars[destination].buttons.firstMatch.tap()
                XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 5))
            }
        }
        tapWhenReady(app.buttons["home-settings"], in: app)
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        app.navigationBars["设置"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["home-entry-BC"].exists)
    }

    /// Run with an accessibility content size to verify the two-column layout becomes a list.
    func testHomeLaunchpadAccessibilityLayout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 10))
        for (section, first, second) in [("家庭", "家务", "客服"), ("玩转", "视频", "英语"), ("个人", "心态", "工作")] {
            tapWhenReady(app.tabBars.buttons[section], in: app)
            let firstLink = app.buttons["home-entry-" + first]
            let secondLink = app.buttons["home-entry-" + second]
            XCTAssertTrue(firstLink.waitForExistence(timeout: 5))
            XCTAssertTrue(secondLink.exists)
            XCTAssertEqual(firstLink.frame.minX, secondLink.frame.minX, accuracy: 1)
            XCTAssertGreaterThan(secondLink.frame.minY, firstLink.frame.maxY)
            XCTAssertGreaterThanOrEqual(firstLink.frame.height, 44)
            XCTAssertGreaterThanOrEqual(secondLink.frame.height, 44)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Accessible-launchpad-" + section
            capture.lifetime = .keepAlways
            add(capture)
        }
        tapWhenReady(app.buttons["home-entry-BC"], in: app)
        XCTAssertTrue(app.navigationBars.firstMatch.buttons.firstMatch.waitForExistence(timeout: 5))
    }

    func testPhaseTwoVisualWalkthrough() throws {
        let app = XCUIApplication()
        app.launch()
        try XCTSkipUnless(app.tabBars.buttons["看板"].waitForExistence(timeout: 10), "只读视觉走查需要已登录的模拟器。")
        for title in ["家庭", "玩转", "个人", "资料库", "看板"] {
            tapWhenReady(app.tabBars.buttons[title], in: app)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Phase two " + title
            capture.lifetime = .keepAlways
            add(capture)
        }
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["关系"], in: app)
        tapWhenReady(app.buttons["bc"], in: app)
        tapWhenReady(app.buttons["聊天原文"], in: app)
        XCTAssertTrue(app.buttons["筛选聊天记录"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2026-07-07")).firstMatch.waitForExistence(timeout: 10))
        let chat = XCTAttachment(screenshot: app.screenshot())
        chat.name = "Phase two chat"
        chat.lifetime = .keepAlways
        add(chat)
        tapWhenReady(app.buttons["筛选聊天记录"], in: app)
        let search = app.textFields["搜索聊天内容"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("不存在的搜索结果-phase-two", into: search)
        tapWhenReady(app.buttons["应用筛选"], in: app)
        XCTAssertTrue(app.staticTexts["没有符合条件的消息"].waitForExistence(timeout: 10))
        for _ in 0..<5 where !app.buttons["筛选聊天记录"].isHittable { app.swipeDown() }
        tapWhenReady(app.buttons["筛选聊天记录"], in: app)
        tapWhenReady(app.buttons["重置筛选"], in: app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2026-07-07")).firstMatch.waitForExistence(timeout: 10))
    }

    func testOfflineDraftSurvivesRestartAndResolvesConflict() async throws {
        continueAfterFailure = false
        let fixture = try JSONDecoder().decode(Fixture.self, from: await control("fixture"))
        let app = XCUIApplication()
        app.launch()

        if app.navigationBars["2027 年规划"].waitForExistence(timeout: 3) {
            app.tabBars.buttons["个人"].tap()
            tapWhenReady(app.buttons["设置"], in: app)
            app.buttons["退出登录"].firstMatch.tap()
            tapWhenReady(app.buttons["确认退出"], in: app)
        }

        XCTAssertTrue(app.navigationBars["登录 MetaSelf"].waitForExistence(timeout: 10))
        enter(server.absoluteString, into: app.textFields.element(boundBy: 0))
        enter(fixture.email, into: app.textFields.element(boundBy: 1))
        enter(fixture.password, into: app.secureTextFields.firstMatch)
        app.buttons["登录"].tap()
        XCTAssertTrue(app.staticTexts[fixture.initialName].waitForExistence(timeout: 15), app.debugDescription)

        // Password AutoFill presents a system-owned sheet after credential entry on some runtimes.
        let later = app.buttons.matching(NSPredicate(format: "label IN %@", ["以后", "Not Now"])).firstMatch
        if later.waitForExistence(timeout: 8) { later.tap() }

        _ = try await control("disconnect")
        tapWhenReady(app.buttons["编辑"], in: app)
        tapWhenReady(app.buttons[fixture.initialName], in: app)
        let edit = app.textFields["板块名称"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 8))
        enter(fixture.draftName, into: edit)
        XCTAssertEqual(edit.value as? String, fixture.draftName)
        tapWhenReady(app.buttons["保存草稿"], in: app)
        XCTAssertTrue(app.staticTexts[fixture.draftName].waitForExistence(timeout: 10), app.debugDescription)

        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts[fixture.draftName].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["草稿已保存在本机，等待同步。"].exists)
        _ = try await control("compete")
        _ = try await control("reconnect")

        let retry = app.buttons["重试同步"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        retry.tap()
        let compare = app.buttons["查看服务器版本"]
        XCTAssertTrue(compare.waitForExistence(timeout: 12), app.debugDescription)
        compare.tap()
        XCTAssertTrue(app.staticTexts[fixture.competingName].waitForExistence(timeout: 8))
        app.navigationBars["服务器版本"].buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts[fixture.draftName].waitForExistence(timeout: 8))

        app.buttons["用草稿覆盖服务器"].tap()
        tapWhenReady(app.buttons["用本机草稿更新服务器"], in: app)
        let synced = try JSONDecoder().decode(PlanReceipt.self, from: await control("await-synced"))
        XCTAssertEqual(synced.name, fixture.draftName)
        XCTAssertEqual(synced.version, 3)
        try await verifyFamily(in: app)
        try await verifyBody(in: app)
        try await verifyRelation(fixture, in: app)
        verifyMind(in: app)
        verifyWork(in: app)
        try await verifyPlay(in: app)
        verifyLibrary(in: app)
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["设置"], in: app)
            app.buttons["退出登录"].firstMatch.tap()
            tapWhenReady(app.buttons["确认退出"], in: app)
        XCTAssertTrue(app.navigationBars["登录 MetaSelf"].waitForExistence(timeout: 8))
    }

    private func verifyMind(in app: XCUIApplication) {
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["心态"], in: app)
        tapWhenReady(app.buttons["修改情绪"], in: app)
        let words = app.descendants(matching: .any).matching(identifier: "常见情绪").firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 8), app.debugDescription)
        enter("Steady", into: words)
        tapWhenReady(app.buttons["保存"], in: app)
        XCTAssertTrue(app.staticTexts["Steady"].waitForExistence(timeout: 10), app.debugDescription)

        tapWhenReady(app.buttons["NPD · 识别与应对"], in: app)
        XCTAssertTrue(app.buttons["查看应对"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["NPD · 识别与应对"].buttons.firstMatch.tap()
        app.navigationBars["心态"].buttons.firstMatch.tap()
    }

    private func verifyWork(in app: XCUIApplication) {
        tapWhenReady(app.buttons["工作"], in: app)
        selectWorkSegment("档案", in: app)
        tapWhenReady(app.buttons["编辑公司"], in: app)
        enter("Studio North", into: app.textFields["公司"])
        tapWhenReady(app.buttons["保存"], in: app)
        XCTAssertTrue(app.staticTexts["Studio North"].waitForExistence(timeout: 10), app.debugDescription)
        selectWorkSegment("证件", in: app)
        XCTAssertTrue(app.buttons["添加证件"].waitForExistence(timeout: 8), app.debugDescription)
        selectWorkSegment("工作资产", in: app)
        XCTAssertTrue(app.buttons["work-assets-upload"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["工作"].buttons.firstMatch.tap()
    }

    private func verifyPlay(in app: XCUIApplication) async throws {
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        XCTAssertTrue(app.navigationBars["玩转"].waitForExistence(timeout: 8))
        for label in ["财商", "玩商", "视频", "英语"] {
            XCTAssertTrue(app.buttons[label].exists, app.debugDescription)
        }

        tapWhenReady(app.buttons["财商"], in: app)
        XCTAssertTrue(app.buttons["更新资产"].waitForExistence(timeout: 12), app.debugDescription)
        let visibility = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["隐藏资产金额", "显示资产金额"]
        )).firstMatch
        let initialVisibility = visibility.label
        tapWhenReady(visibility, in: app)
        XCTAssertNotEqual(visibility.label, initialVisibility)
        tapWhenReady(visibility, in: app)
        app.navigationBars["财商"].buttons.firstMatch.tap()

        tapWhenReady(app.buttons["英语"], in: app)
        let hotel = app.staticTexts["酒店入住"]
        XCTAssertTrue(hotel.waitForExistence(timeout: 8), app.debugDescription)
        hotel.tap()
        let phrase = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "I have a reservation")).firstMatch
        XCTAssertTrue(phrase.waitForExistence(timeout: 8), app.debugDescription)
        tapWhenReady(app.buttons["话题"], in: app)
        tapWhenReady(app.buttons["寄存行李"], in: app)
        let luggage = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "leave my luggage")).firstMatch
        XCTAssertTrue(luggage.waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["酒店入住"].buttons.firstMatch.tap()
        app.navigationBars["旅行场景口语"].buttons.firstMatch.tap()

        tapWhenReady(app.buttons["视频"], in: app)
        let editVideo = app.buttons["编辑Simulator clip"]
        XCTAssertTrue(editVideo.waitForExistence(timeout: 12), app.debugDescription)
        let player = app.descendants(matching: .any).matching(identifier: "play-video-player").firstMatch
        let playable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            player.exists && (player.value as? String) == "可播放"
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [playable], timeout: 10), .completed, app.debugDescription)
        tapWhenReady(editVideo, in: app)
        enter("Renamed simulator clip", into: app.textFields["标题"])
        tapWhenReady(app.buttons["保存"], in: app)
        XCTAssertTrue(app.buttons["编辑Renamed simulator clip"].waitForExistence(timeout: 10), app.debugDescription)
        app.navigationBars["视频"].buttons.firstMatch.tap()

        openPlayPlaces(in: app)
        tapWhenReady(app.buttons["记录地点"], in: app)
        enter("City park", into: app.textFields["商圈"])
        enter("Evening stroll", into: app.textFields["项目"])
        tapWhenReady(app.buttons["保存"], in: app)
        XCTAssertTrue(app.staticTexts["City park"].waitForExistence(timeout: 10), app.debugDescription)
        tapWhenReady(app.buttons["play-trip-Weekend trip"], in: app)
        XCTAssertTrue(app.staticTexts["Walk along the shore"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["2026-11-29"].firstMatch.exists)

        _ = try await control("disconnect")
        app.terminate()
        app.launch()
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        openPlayPlaces(in: app)
        tapWhenReady(app.buttons["play-trip-Weekend trip"], in: app)
        XCTAssertTrue(app.staticTexts["Walk along the shore"].waitForExistence(timeout: 8))
        _ = try await control("reconnect")
    }

    private func openPlayPlaces(in app: XCUIApplication) {
        tapWhenReady(app.buttons["玩商"], in: app)
        tapWhenReady(app.buttons["去哪玩"], in: app)
        XCTAssertTrue(app.staticTexts["Harbour"].waitForExistence(timeout: 12), app.debugDescription)
    }

    private func verifyFamily(in app: XCUIApplication) async throws {
        app.tabBars.buttons["家庭"].tap()
        tapWhenReady(app.buttons["懒人世界"], in: app)
        let recipe = app.staticTexts["懒人 A 套餐"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 12), app.debugDescription)
        recipe.tap()
        XCTAssertTrue(app.staticTexts["娃娃菜"].waitForExistence(timeout: 8), app.debugDescription)
        tapWhenReady(app.buttons["补货 娃娃菜"], in: app)
        XCTAssertTrue(app.buttons["已加入 娃娃菜"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["懒人 A 套餐"].buttons.firstMatch.tap()

        enter("Milk", into: app.textFields["添加补货物品"])
        tapWhenReady(app.buttons["加入补货"], in: app)
        tapWhenReady(app.buttons["标记已购 Milk"], in: app)
        XCTAssertTrue(app.buttons["撤销已购 Milk"].waitForExistence(timeout: 8))
        let done = try JSONDecoder().decode(ShoppingReceipt.self, from: await control("shopping"))
        XCTAssertEqual(done.name, "Milk")
        XCTAssertNotNil(done.completedAt)

        tapWhenReady(app.buttons["撤销已购 Milk"], in: app)
        XCTAssertTrue(app.buttons["标记已购 Milk"].waitForExistence(timeout: 8))
        let undone = try JSONDecoder().decode(ShoppingReceipt.self, from: await control("shopping"))
        XCTAssertEqual(undone.name, "Milk")
        XCTAssertNil(undone.completedAt)

        tapWhenReady(app.buttons["新增方案"], in: app)
        enter("Quick dinner", into: app.textFields["名称"])
        tapWhenReady(app.buttons["保存方案"], in: app)
        let dinner = app.staticTexts["Quick dinner"].firstMatch
        if !dinner.exists || !dinner.isHittable { app.swipeUp() }
        tapWhenReady(dinner, in: app)
        tapWhenReady(app.buttons["厨房做法"], in: app)
        XCTAssertTrue(app.staticTexts["烹饪流程"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["Quick dinner"].buttons.firstMatch.tap()
        app.navigationBars["Quick dinner"].buttons.firstMatch.tap()
        app.navigationBars["懒人世界"].buttons.firstMatch.tap()

        tapWhenReady(app.buttons["家务"], in: app)
        tapWhenReady(app.buttons["chores-add"], in: app)
        enter("Wipe the desk", into: app.descendants(matching: .any).matching(identifier: "family-chore-text").firstMatch)
        tapWhenReady(app.buttons["保存"], in: app)
        tapWhenReady(app.buttons["chores-cadence-DAILY"], in: app)
        XCTAssertTrue(app.buttons["编辑家务 Wipe the desk"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["日常家务"].buttons.firstMatch.tap()
        app.navigationBars["家务"].buttons.firstMatch.tap()

        tapWhenReady(app.buttons["客服"], in: app)
        tapWhenReady(app.buttons["support-add"], in: app)
        enter("Coffee maker", into: app.textFields["设备"])
        enter("Warranty email", into: app.descendants(matching: .any).matching(identifier: "family-support-contact").firstMatch)
        tapWhenReady(app.buttons["保存"], in: app)
        let coffeeMaker = app.staticTexts["Coffee maker"].firstMatch
        for _ in 0..<3 where !coffeeMaker.exists || !coffeeMaker.isHittable { app.swipeUp() }
        XCTAssertTrue(coffeeMaker.waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars["客服"].buttons.firstMatch.tap()
    }

    private func verifyLibrary(in app: XCUIApplication) {
        tapWhenReady(app.tabBars.buttons["资料库"], in: app)
        tapWhenReady(app.buttons["library-topic-ai"], in: app)
        tapWhenReady(app.buttons["记一条"].firstMatch, in: app)
        enter("Knowledge note from iOS", into: app.descendants(matching: .any).matching(identifier: "library-article-body").firstMatch)
        tapWhenReady(app.buttons["保存"], in: app)
        XCTAssertTrue(app.staticTexts["Knowledge note from iOS"].waitForExistence(timeout: 8), app.debugDescription)
    }

    private func verifyBody(in app: XCUIApplication) async throws {
        openBody(in: app)
        _ = try await control("disconnect")
        enter("68.4", into: app.textFields["体重（kg）"])
        tapWhenReady(app.buttons["保存体重"], in: app)
        XCTAssertTrue(app.staticTexts["待同步"].waitForExistence(timeout: 8))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["2027 年规划"].waitForExistence(timeout: 10))
        openBody(in: app)
        XCTAssertTrue(app.staticTexts["待同步"].waitForExistence(timeout: 8))
        _ = try await control("reconnect")
        tapWhenReady(app.buttons["重试"], in: app)
        let measures = try JSONDecoder().decode([MeasureReceipt].self, from: await control("await-weight"))
        XCTAssertEqual(measures.map(\.weightKg), [68.4])
        XCTAssertTrue(app.staticTexts["待同步"].waitForNonExistence(timeout: 8))
        app.navigationBars["身体记录"].buttons.firstMatch.tap()
        app.navigationBars["身体"].buttons.firstMatch.tap()
    }

    private func openBody(in app: XCUIApplication) {
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["身体"], in: app)
        tapWhenReady(app.buttons["身体记录"], in: app)
        XCTAssertTrue(app.navigationBars["身体记录"].waitForExistence(timeout: 8))
    }

    private func verifyRelation(_ fixture: Fixture, in app: XCUIApplication) async throws {
        openRelation(in: app)
        tapWhenReady(app.buttons["选择照片"], in: app)
        let asset = app.descendants(matching: .any).matching(NSPredicate(
            format: "label MATCHES %@", "(Photo|照片)[,，].*"
        )).firstMatch
        tapWhenReady(asset, in: app)
        let caption = app.textFields["照片说明（选填）"]
        XCTAssertTrue(caption.waitForExistence(timeout: 12), app.debugDescription)
        enter("Offline photo", into: caption)
        _ = try await control("disconnect")
        tapWhenReady(app.buttons["保存并上传"], in: app)
        let pending = app.staticTexts["照片已保存在本机，等待上传。"]
        XCTAssertTrue(pending.waitForExistence(timeout: 8))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["2027 年规划"].waitForExistence(timeout: 10))
        openRelation(in: app)
        XCTAssertTrue(pending.waitForExistence(timeout: 8))
        _ = try await control("reconnect")
        tapWhenReady(app.buttons["重试"], in: app)
        let uploaded = try JSONDecoder().decode([PhotoReceipt].self, from: await control("await-photo"))
        XCTAssertEqual(uploaded.map(\.caption), ["Offline photo"])
        let photo = app.staticTexts["Offline photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), app.debugDescription)
        photo.tap()
        XCTAssertTrue(app.images["relation-photo-preview"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars[fixture.personName].buttons.firstMatch.tap()
        app.navigationBars["关系照片"].buttons.firstMatch.tap()
        let person = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "relation-person-", fixture.personName
        )).firstMatch
        tapWhenReady(person, in: app)
        tapWhenReady(app.buttons["照片墙"], in: app)
        XCTAssertTrue(app.staticTexts["Offline photo"].waitForExistence(timeout: 10), app.debugDescription)
        app.navigationBars["照片墙"].buttons.firstMatch.tap()
        app.navigationBars[fixture.personName].buttons.firstMatch.tap()
        app.navigationBars["关系"].buttons.firstMatch.tap()
    }

    private func openRelation(in app: XCUIApplication) {
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["关系"], in: app)
        tapWhenReady(app.buttons["关系照片"], in: app)
        XCTAssertTrue(app.navigationBars["关系照片"].waitForExistence(timeout: 8))
    }

    private func selectWorkSegment(_ title: String, in app: XCUIApplication) {
        let button = app.segmentedControls.buttons[title]
        tapWhenReady(button, in: app)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
        if XCTWaiter.wait(for: [selected], timeout: 2) != .completed {
            button.tap()
        }
        XCTAssertTrue(button.isSelected, app.debugDescription)
    }

    private func setPrivateView(in app: XCUIApplication) {
        tapWhenReady(app.buttons["home-settings"], in: app)
        tapWhenReady(app.buttons["模型设置"], in: app)
        let toggle = app.buttons["model-private-view"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
        if !toggle.isSelected { toggle.tap() }
        XCTAssertTrue(toggle.isSelected)
        app.navigationBars["模型设置"].buttons.firstMatch.tap()
        app.navigationBars["设置"].buttons.firstMatch.tap()
    }

    private func tapWhenReady(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<8 {
            if element.exists && element.isHittable { break }
            app.swipeUp()
        }
        let later = app.buttons.matching(NSPredicate(format: "label IN %@", ["以后", "Not Now"])).firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            if later.exists && later.isHittable { later.tap() }
            return element.exists && element.isHittable && element.isEnabled
        }, object: nil)
        let result = XCTWaiter.wait(for: [ready], timeout: 12)
        if result != .completed {
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Control not ready"
            add(capture)
        }
        XCTAssertEqual(result, .completed, app.debugDescription)
        element.tap()
    }

    private func enter(_ text: String, into field: XCUIElement) {
        field.tap()
        if let value = field.value as? String, value != field.placeholderValue, !value.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText(text)
    }

    private func control(_ action: String) async throws -> Data {
        let url = server.appendingPathComponent("simulator-test").appendingPathComponent(action)
        let (data, response) = try await URLSession.shared.data(from: url)
        let status = try XCTUnwrap((response as? HTTPURLResponse)?.statusCode)
        guard status == 200 else {
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "Test fixture returned HTTP \(status) for \(action)"])
        }
        return data
    }

    private struct Fixture: Decodable {
        let email: String
        let password: String
        let initialName: String
        let draftName: String
        let competingName: String
        let personName: String
    }

    private struct PhotoReceipt: Decodable {
        let caption: String
    }

    private struct MeasureReceipt: Decodable {
        let weightKg: Double
    }

    private struct ShoppingReceipt: Decodable {
        let name: String?
        let completedAt: String?
    }

    private struct PlanReceipt: Decodable {
        let name: String
        let version: Int
    }
}
