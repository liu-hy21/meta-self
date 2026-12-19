import XCTest

@MainActor
final class MetaSelfAppUITests: XCTestCase {
    private let server = URL(string: "http://127.0.0.1:33403")!

    #if TODAY_CHECKS
    func testTodayOutfitOnLaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-today-fixture", "-metaself.offlineMode", "YES", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let today = app.tabBars.buttons["今天"]
        XCTAssertTrue(today.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(today.isSelected)
        XCTAssertLessThan(today.frame.minX, app.tabBars.buttons["家庭"].frame.minX)
        let confirm = app.buttons["today-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 12), app.debugDescription)
        XCTAssertTrue(confirm.isHittable)
        XCTAssertTrue(app.staticTexts["有雨，出门带伞。"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Today • simulator fixture"
        shot.lifetime = .keepAlways
        add(shot)
        confirm.tap()
        XCTAssertTrue(app.buttons["已选这套"].waitForExistence(timeout: 4))
        app.swipeLeft()
        XCTAssertTrue(app.buttons["今天穿这套"].waitForExistence(timeout: 5), app.debugDescription)
        app.tabBars.buttons["家庭"].tap()
        today.tap()
        XCTAssertTrue(app.buttons["已选这套"].waitForExistence(timeout: 5))
        app.buttons["today-weather"].tap()
        XCTAssertTrue(app.navigationBars["当地天气"].waitForExistence(timeout: 5))

        for mode in ["-today-dark", "-today-large"] {
            app.terminate()
            app.launchArguments = ["-today-fixture", "-metaself.offlineMode", "YES", "-AppleLanguages", "(zh-Hans)", mode]
            app.launch()
            XCTAssertTrue(confirm.waitForExistence(timeout: 20), app.debugDescription)
            let snapshot = XCTAttachment(screenshot: app.screenshot())
            snapshot.name = mode
            snapshot.lifetime = .keepAlways
            add(snapshot)
            if !confirm.isHittable { app.swipeUp() }
            XCTAssertTrue(confirm.isHittable)
        }
    }
    func testSpeakingMaterialsOffline() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-today-fixture", "-metaself.offlineMode", "YES",
            "-metaself.nav.mode.v1", "attention", "-metaself.privacy.presentationMode.v1", "NO",
            "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        tapWhenReady(app.tabBars.buttons["Dots"], in: app)
        tapWhenReady(app.descendants(matching: .any)["speaking-todo"], in: app)
        let field = app.descendants(matching: .any)["speaking-text"]
        tapWhenReady(field, in: app)
        field.typeText("I build data services.")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.staticTexts["I build data services."].waitForExistence(timeout: 8))
    }

    func testInboxAndTextOnlyIdeaOffline() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let base = ["-today-fixture", "-inbox-fixture", "-metaself.offlineMode", "YES",
                    "-metaself.nav.mode.v1", "attention", "-metaself.privacy.presentationMode.v1", "NO",
                    "-AppleLanguages", "(zh-Hans)"]
        for appearance in ["light", "dark", "large"] {
            app.launchArguments = base + (appearance == "light" ? [] : ["-today-" + appearance])
            app.launch()
            tapWhenReady(app.tabBars.buttons["Dots"], in: app)
            XCTAssertTrue(app.buttons["dot-header-profile"].exists)
            XCTAssertTrue(app.staticTexts["把想到的第一句话留住。"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["有些答案是在路上找到的。"].exists)
            XCTAssertFalse(app.textFields.firstMatch.exists)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Inbox-" + appearance
            shot.lifetime = .keepAlways
            add(shot)
            app.staticTexts["把想到的第一句话留住。"].tap()
            XCTAssertTrue(app.navigationBars["想法资产"].waitForExistence(timeout: 5))
            app.terminate()
        }

        app.launchArguments = base.filter { $0 != "-inbox-fixture" }
        app.launch()
        tapWhenReady(app.tabBars.buttons["Dots"], in: app)
        XCTAssertTrue(app.staticTexts["暂无收到的内容"].exists)
        XCTAssertFalse(app.staticTexts["接收你收藏的名言和记录的想法。"].exists)
        tapWhenReady(app.buttons["dot-header-profile"], in: app)
        XCTAssertTrue(app.navigationBars["形象定制"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["外形"].exists)
        tapWhenReady(app.buttons["星星"], in: app)
        tapWhenReady(app.buttons["完成"], in: app)
        XCTAssertEqual(app.buttons["dot-header-profile"].value as? String, "星星")
        app.terminate()

        app.launchArguments = base.map { $0 == "attention" ? "domain" : $0 }
        app.launch()
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["home-entry-想法资产"], in: app)
        tapWhenReady(app.buttons["idea-asset-add"], in: app)
        let field = app.descendants(matching: .any).matching(identifier: "idea-asset-text").firstMatch
        tapWhenReady(field, in: app)
        let text = "Offline text " + UUID().uuidString.prefix(6)
        field.typeText(String(text))
        tapWhenReady(app.buttons["idea-asset-save"], in: app)
        let saved = app.buttons.matching(NSPredicate(format: "label == %@", String(text))).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        saved.tap()
        XCTAssertTrue(app.staticTexts[String(text)].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["idea-photo-viewer"].exists)
    }
    #endif

    func testRedesignedHomeScreensNavigationAndIdentifiers() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        // 1. Default Privacy Mode: 我的住宅、礼物、家庭资产、全流程、工作 are hidden; 名言 stays visible with only 硅谷王川 & 其他
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        for id in ["home-entry-厨房", "home-entry-家务", "home-entry-客服"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable \(id)")
        }
        let choresHeight = app.buttons["home-entry-家务"].frame.height
        XCTAssertFalse(app.buttons["home-entry-我的住宅"].exists)
        XCTAssertFalse(app.buttons["home-entry-礼物"].exists)
        XCTAssertFalse(app.buttons["home-entry-家庭资产"].exists)
        capture("Home-Family-Privacy")

        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        XCTAssertTrue(app.navigationBars["玩转"].waitForExistence(timeout: 5))
        for id in ["home-entry-财商", "home-entry-英语", "home-entry-好吃加好玩", "home-entry-名言", "home-entry-衣橱"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable \(id)")
        }
        XCTAssertEqual(choresHeight, app.buttons["home-entry-英语"].frame.height, accuracy: 1)
        XCTAssertFalse(app.buttons["home-entry-全流程"].exists)
        capture("Home-Play-Privacy")

        tapWhenReady(app.buttons["home-entry-名言"], in: app)
        XCTAssertTrue(app.buttons["play-quote-group-WANG_CHUAN"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["play-quote-group-OTHER"].exists)
        XCTAssertFalse(app.buttons["play-quote-group-OWN"].exists)
        XCTAssertFalse(app.buttons["play-quote-group-JUDGMENT"].exists)
        app.navigationBars["名言"].buttons.firstMatch.tap()

        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        XCTAssertTrue(app.navigationBars["个人"].waitForExistence(timeout: 5))
        for id in ["home-entry-身体", "home-entry-心态", "home-entry-想法资产", "home-entry-BC", "home-settings"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable \(id)")
        }
        XCTAssertFalse(app.buttons["home-entry-工作"].exists)
        capture("Home-Personal-Privacy")

        // 2. Toggle shield in 模型设置 to enter Open Mode: all hidden modules appear
        setPrivateView(in: app)

        for id in ["home-entry-身体", "home-entry-心态", "home-entry-工作", "home-entry-想法资产", "home-entry-BC", "home-settings"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing open-mode \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable open-mode \(id)")
        }
        capture("Home-Personal-Open")

        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        for id in ["home-entry-厨房", "home-entry-家务", "home-entry-客服", "home-entry-我的住宅", "home-entry-礼物", "home-entry-家庭资产"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing open-mode \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable open-mode \(id)")
        }
        capture("Home-Family-Open")

        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        for id in ["home-entry-财商", "home-entry-全流程", "home-entry-英语", "home-entry-好吃加好玩", "home-entry-名言", "home-entry-衣橱"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "Missing open-mode \(id)")
            XCTAssertTrue(app.buttons[id].isHittable, "Not hittable open-mode \(id)")
        }
        capture("Home-Play-Open")
    }

    func testMyHomeDigitalTwinFlows() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "YES", "-AppleLanguages", "(zh-Hans)"]
        app.launch()

        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        func openMyHome() {
            tapWhenReady(app.tabBars.buttons["家庭"], in: app)
            if !app.buttons["home-entry-我的住宅"].waitForExistence(timeout: 3) {
                tapWhenReady(app.tabBars.buttons["个人"], in: app)
                setPrivateView(in: app)
                tapWhenReady(app.tabBars.buttons["家庭"], in: app)
            }
            tapWhenReady(app.buttons["home-entry-我的住宅"], in: app)
        }

        openMyHome()
        XCTAssertTrue(app.navigationBars["我的住宅"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["myhome-tab-space"].exists)
        XCTAssertTrue(app.buttons["myhome-tab-assets"].exists)
        XCTAssertTrue(app.buttons["myhome-tab-design"].exists)
        XCTAssertTrue(app.buttons["myhome-tab-archive"].exists)
        capture("MyHome-Space-Architectural")

        // Switch 2D floor plan to Furniture layer & open dining table asset directly
        tapWhenReady(app.buttons["floorplan-layer-furniture"], in: app)
        capture("MyHome-Space-Furniture")
        tapWhenReady(app.buttons["floorplan-asset-asset-dining-table"], in: app)
        XCTAssertTrue(app.navigationBars["资产档案"].waitForExistence(timeout: 5))
        capture("MyHome-Asset-Detail-From-FloorPlan")
        app.navigationBars["资产档案"].buttons["完成"].tap()

        // Open 3D roam view and verify modes
        tapWhenReady(app.buttons["home-3d-enter-roam"], in: app)
        XCTAssertTrue(app.buttons["home-3d-mode-firstPerson"].waitForExistence(timeout: 5))
        capture("MyHome-3D-Aerial")
        app.buttons["home-3d-mode-firstPerson"].tap()
        capture("MyHome-3D-FirstPerson")
        app.buttons["home-3d-close"].tap()

        // Switch to Assets tab
        tapWhenReady(app.buttons["myhome-tab-assets"], in: app)
        XCTAssertTrue(app.buttons["myhome-asset-row-asset-dining-table"].waitForExistence(timeout: 5))
        capture("MyHome-Assets")

        // Switch to Design tab
        tapWhenReady(app.buttons["myhome-tab-design"], in: app)
        XCTAssertTrue(app.buttons["myhome-design-card-design-wall-cabinet"].waitForExistence(timeout: 5))
        capture("MyHome-Design")

        // Switch to Archive tab and test local checklist persistence
        tapWhenReady(app.buttons["myhome-tab-archive"], in: app)
        let check = app.buttons["myhome-check-chk-room-dims"]
        if !check.isHittable { app.swipeUp() }
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        let initialValue = check.value as? String
        check.tap()
        let toggledValue = initialValue == "已完成" ? "待完善" : "已完成"
        XCTAssertEqual(check.value as? String, toggledValue)
        capture("MyHome-Archive-Checklist")

        // Relaunch and confirm local persistence
        app.terminate()
        app.launch()
        openMyHome()
        tapWhenReady(app.buttons["myhome-tab-archive"], in: app)
        if !check.isHittable { app.swipeUp() }
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertEqual(check.value as? String, toggledValue)
        // Restore state
        check.tap()
        XCTAssertEqual(check.value as? String, initialValue)
    }

    func testMusicLibraryOpensFromCenteredPlaybackControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        XCTAssertFalse(app.tabBars.buttons["音乐"].exists)
        tapWhenReady(app.navigationBars.buttons["home-music"], in: app)

        let mode = app.buttons["music-playback-mode"]
        let play = app.buttons["music-play-pause"]
        let next = app.buttons["下一首"]
        let library = app.buttons["music-library"]
        for button in [mode, play, next, library] {
            XCTAssertTrue(button.waitForExistence(timeout: 5))
        }

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Music player"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        XCTAssertEqual(library.frame.midY, next.frame.midY, accuracy: 2)
        XCTAssertGreaterThan(library.frame.minX, next.frame.maxX)
        XCTAssertEqual(play.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(play.frame.midX - mode.frame.midX, library.frame.midX - play.frame.midX, accuracy: 2)

        XCTAssertEqual(mode.value as? String, "顺序播放")
        for title in ["随机播放", "单曲循环", "顺序播放"] {
            tapWhenReady(mode, in: app)
            XCTAssertEqual(mode.value as? String, title)
        }

        tapWhenReady(library, in: app)
        XCTAssertTrue(app.navigationBars["曲库"].waitForExistence(timeout: 5))
        let sheet = XCTAttachment(screenshot: app.screenshot())
        sheet.name = "Music library"
        sheet.lifetime = .keepAlways
        add(sheet)
        tapWhenReady(app.buttons["完成"], in: app)
        XCTAssertTrue(library.isHittable)
    }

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
        tapWhenReady(app.buttons["第一张照片"], in: app)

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

        savePhotoFromContextMenu(image, in: app)
        image.doubleTap()
        expectZoom("100%")
        image.swipeLeft()
        let next = app.images.matching(NSPredicate(format: "identifier == %@ AND label == %@", "relation-photo-preview", "第二张照片")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertFalse(photoSaveAction(in: app).exists)
        next.press(forDuration: 1.2)
        XCTAssertTrue(photoSaveAction(in: app).waitForExistence(timeout: 6), app.debugDescription)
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

        func verifyPreview(imageID: String) {
            let image = app.images[imageID].firstMatch
            XCTAssertTrue(image.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertEqual(image.value as? String, "100%")
            XCTAssertFalse(photoSaveAction(in: app).exists)
            back()
        }

        tapWhenReady(app.buttons["home-entry-工作"], in: app)
        tapWhenReady(app.otherElements["work-sections"].buttons["证件"], in: app)
        let credentialID = "work-credential-photo-preview"
        func credentialPreview(_ name: String) -> XCUIElement {
            app.images.matching(NSPredicate(format: "identifier == %@ AND label == %@", credentialID, name)).firstMatch
        }
        let firstTile = app.buttons["work-credential-photo-wp"]
        let secondTile = app.buttons["work-credential-photo-wp-next"]
        XCTAssertTrue(firstTile.waitForExistence(timeout: 10))
        if secondTile.exists {
            let second = credentialPreview("备用证件")
            let first = credentialPreview("测试证件")
            tapWhenReady(secondTile, in: app)
            XCTAssertTrue(app.navigationBars["备用证件"].waitForExistence(timeout: 5))
            XCTAssertTrue(second.waitForExistence(timeout: 10), app.debugDescription)
            second.swipeRight()
            XCTAssertTrue(app.navigationBars["测试证件"].waitForExistence(timeout: 5))
            XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
            first.swipeLeft()
            XCTAssertTrue(app.navigationBars["备用证件"].waitForExistence(timeout: 5))
            XCTAssertTrue(second.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertEqual(second.value as? String, "100%")
            savePhotoFromContextMenu(second, in: app)
            back()
        } else {
            tapWhenReady(firstTile, in: app)
            verifyPreview(imageID: credentialID)
        }
        tapWhenReady(app.otherElements["work-sections"].buttons["工作资产"], in: app)
        tapWhenReady(app.buttons["work-asset-wa"], in: app)
        tapWhenReady(app.buttons["查看图片"], in: app)
        verifyPreview(imageID: "work-asset-full-photo")
        back()
        back()

        tapWhenReady(app.buttons["home-entry-身体"], in: app)
        tapWhenReady(app.buttons["身体记录"], in: app)
        tapWhenReady(app.otherElements["body-record-sections"].buttons["看病"], in: app)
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

    private func photoSaveAction(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "label IN %@", ["保存到相册", "Save to Photos"]
        )).firstMatch
    }

    private func savePhotoFromContextMenu(_ target: XCUIElement, in app: XCUIApplication) {
        let action = photoSaveAction(in: app)
        XCTAssertFalse(action.exists)
        target.press(forDuration: 1.2)
        XCTAssertTrue(action.waitForExistence(timeout: 6), app.debugDescription)
        action.tap()

        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if permission.waitForExistence(timeout: 4) {
            let allow = permission.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "好", "Allow", "OK"])).firstMatch
            XCTAssertTrue(allow.exists, permission.debugDescription)
            allow.tap()
        }
        let status = app.descendants(matching: .any).matching(identifier: "photo-viewer-save-status").firstMatch
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "已保存到相册"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 12), .completed, app.debugDescription)
        XCTAssertFalse(action.exists)
    }

    func testBCRemoteLivePhotoPagingPlaybackAndSave() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-live-photo-qa-ready") else {
            throw XCTSkip("需要包含实况照片的独立照片测试服务。")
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

        func preview(_ name: String) -> XCUIElement {
            app.images.matching(NSPredicate(
                format: "identifier == %@ AND label == %@", "relation-photo-preview", name
            )).firstMatch
        }

        func waitForHittable(_ element: XCUIElement) {
            let visible = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND hittable == true"), object: element
            )
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 12), .completed, app.debugDescription)
        }

        tapWhenReady(app.tabBars.buttons["个人"], in: app)
        tapWhenReady(app.buttons["home-entry-BC"], in: app)
        tapWhenReady(app.buttons["第一张照片"], in: app)
        let first = preview("第一张照片")
        let second = preview("第二张照片")
        let live = preview("实况样本")
        let badge = app.buttons["photo-viewer-live"].firstMatch
        waitForHittable(first)
        first.swipeLeft()
        waitForHittable(second)
        second.swipeLeft()
        waitForHittable(live)
        waitForHittable(badge)
        XCTAssertEqual(badge.label, "实况")
        badge.tap()
        live.press(forDuration: 1.2)
        XCTAssertFalse(photoSaveAction(in: app).exists)
        savePhotoFromContextMenu(badge, in: app)
    }

    func testBCSeededLivePhotoImportRemainsPlayableOffline() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-live-photo-qa-ready") else {
            throw XCTSkip("需要已导入实况样本的 iPhone 模拟器。")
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

        func openWall() {
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            tapWhenReady(app.buttons["home-entry-BC"], in: app)
        }

        openWall()
        let addPhoto = app.buttons["relation-photo-add"]
        XCTAssertTrue(addPhoto.waitForExistence(timeout: 8))
        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openWall()
        tapWhenReady(addPhoto, in: app)

        let assets = app.images.matching(NSPredicate(
            format: "label MATCHES[c] %@", "(Live Photo|Photo|实况照片|照片)[,，].*"
        ))
        XCTAssertTrue(assets.firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        let dismissIntro = app.buttons.matching(NSPredicate(format: "label IN %@", ["关闭", "Close"])).firstMatch
        if dismissIntro.exists && dismissIntro.isHittable { dismissIntro.tap() }
        let labeledLive = assets.matching(NSPredicate(
            format: "label CONTAINS[c] %@ OR label CONTAINS %@", "Live", "实况"
        )).firstMatch
        tapWhenReady(labeledLive.exists ? labeledLive : assets.firstMatch, in: app)
        let done = app.buttons.matching(NSPredicate(
            format: "identifier != %@ AND (label IN %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@)",
            "relation-photo-add", ["完成", "确定", "Done"], "添加", "Add"
        )).firstMatch
        tapWhenReady(done, in: app)

        let review = app.navigationBars["添加照片"]
        XCTAssertTrue(review.waitForExistence(timeout: 12), app.debugDescription)
        let receipt = "实况 " + UUID().uuidString.prefix(8)
        let caption = app.descendants(matching: .any)["relation-photo-caption"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        enter(receipt, into: caption)
        tapWhenReady(app.buttons["relation-photo-confirm"], in: app)
        XCTAssertTrue(review.waitForNonExistence(timeout: 10), app.debugDescription)

        app.terminate()
        app.launch()
        openWall()
        tapWhenReady(app.buttons[receipt], in: app)
        let image = app.images.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "relation-photo-preview", receipt
        )).firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 12), app.debugDescription)
        tapWhenReady(app.buttons["photo-viewer-live"].firstMatch, in: app)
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
            tapWhenReady(app.otherElements["body-record-sections"].buttons["看病"], in: app)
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
        func addQuote(_ text: String, author: String? = nil, title: String = "新增名言") {
            tapWhenReady(app.buttons["play-quote-add"], in: app)
            let composer = app.navigationBars[title]
            XCTAssertTrue(composer.waitForExistence(timeout: 5))
            let date = app.descendants(matching: .any)["play-quote-date"].firstMatch
            XCTAssertEqual(date.exists, title == "新增总结")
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
        let own = "My own summary \(suffix)."
        let judgment = "My own judgment \(suffix)."
        let judgmentGroup = app.buttons["play-quote-group-JUDGMENT"]
        openQuotes()
        XCTAssertEqual(judgmentGroup.label, "判断")
        XCTAssertTrue(app.buttons["play-quote-group-WANG_CHUAN"].label.contains("硅谷王川"))
        XCTAssertTrue(app.buttons["play-quote-group-OTHER"].exists)
        let ownGroup = app.buttons["play-quote-group-OWN"]
        XCTAssertTrue(ownGroup.label.contains("自己"))
        addQuote(fixed)
        capture("Fixed author quotes")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openQuotes()
        XCTAssertTrue(app.staticTexts[fixed].waitForExistence(timeout: 8))
        tapWhenReady(ownGroup, in: app)
        XCTAssertFalse(app.staticTexts[fixed].exists)
        addQuote(own, title: "新增总结")
        capture("Personal summaries")

        tapWhenReady(judgmentGroup, in: app)
        XCTAssertFalse(app.staticTexts[own].exists)
        addQuote(judgment, title: "新增判断")
        capture("Judgments")

        tapWhenReady(app.buttons["play-quote-group-OTHER"], in: app)
        XCTAssertFalse(app.staticTexts[judgment].exists)
        XCTAssertFalse(app.staticTexts[fixed].exists)
        XCTAssertFalse(app.staticTexts[own].exists)
        addQuote(other, author: "Sample Author")
        capture("Other quotes")
        tapWhenReady(app.staticTexts[other], in: app)
        XCTAssertTrue(app.staticTexts["play-quote-detail-text"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Sample Author"].exists)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openQuotes()
        tapWhenReady(judgmentGroup, in: app)
        XCTAssertTrue(app.staticTexts[judgment].waitForExistence(timeout: 8))
        tapWhenReady(app.staticTexts[judgment], in: app)
        let judgmentDetail = app.navigationBars["判断"]
        XCTAssertTrue(judgmentDetail.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["play-quote-detail-text"].label, judgment)
        judgmentDetail.buttons.firstMatch.tap()
        tapWhenReady(app.buttons["play-quote-group-OTHER"], in: app)
        XCTAssertTrue(app.staticTexts[other].waitForExistence(timeout: 8))
        tapWhenReady(ownGroup, in: app)
        XCTAssertTrue(app.staticTexts[own].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts[other].exists)
        tapWhenReady(app.staticTexts[own], in: app)
        XCTAssertTrue(app.navigationBars["总结"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["play-quote-detail-text"].label, own)
        let date = app.staticTexts["play-quote-detail-summary-date"]
        XCTAssertTrue(date.exists)
        XCTAssertNotNil(date.label.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression))
    }

    func testPlayQuoteEditPersistsOfflineAndKeepsItsDate() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()

        func openSummaries() {
            tapWhenReady(app.tabBars.buttons["玩转"], in: app)
            tapWhenReady(app.buttons["home-entry-名言"], in: app)
            tapWhenReady(app.buttons["play-quote-group-OWN"], in: app)
        }

        func addSummary(_ text: String) {
            tapWhenReady(app.buttons["play-quote-add"], in: app)
            XCTAssertTrue(app.navigationBars["新增总结"].waitForExistence(timeout: 5))
            let field = app.descendants(matching: .any)["play-quote-text"].firstMatch
            enter(text, into: field)
            tapWhenReady(app.buttons["保存"], in: app)
            XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
        }

        let suffix = UUID().uuidString.prefix(6)
        let before = "Draft \(suffix)"
        let previous = "Earlier \(suffix)"
        openSummaries()
        addSummary(previous)
        addSummary(before)
        XCTAssertEqual(app.staticTexts[before].frame.height, app.staticTexts[previous].frame.height, accuracy: 1)
        let list = XCTAttachment(screenshot: app.screenshot())
        list.name = "Uniform quote rows"
        list.lifetime = .keepAlways
        add(list)
        tapWhenReady(app.staticTexts[before], in: app)
        let body = app.staticTexts["play-quote-detail-text"]
        let date = app.staticTexts["play-quote-detail-summary-date"].label
        tapWhenReady(app.buttons["play-quote-edit"], in: app)
        let editor = app.navigationBars["编辑总结"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let field = app.descendants(matching: .any)["play-quote-text"].firstMatch
        XCTAssertEqual(field.value as? String, before)
        field.tap()
        field.typeText(" refined ")
        let edited = try XCTUnwrap(field.value as? String).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertNotEqual(edited, before)
        tapWhenReady(editor.buttons["保存"], in: app)
        XCTAssertTrue(editor.waitForNonExistence(timeout: 6))
        XCTAssertEqual(body.label, edited)
        XCTAssertEqual(app.staticTexts["play-quote-detail-summary-date"].label, date)

        app.terminate()
        app.launch()
        openSummaries()
        XCTAssertTrue(app.staticTexts[edited].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[before].exists)
        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openSummaries()
        XCTAssertTrue(app.staticTexts[edited].waitForExistence(timeout: 5))
    }

    func testPlaySavedPlacesSwitchesCategoriesAndKeepsOfflineEdits() throws {
        guard FileManager.default.fileExists(atPath: "/tmp/metaself-saved-places-qa-ready") else {
            throw XCTSkip("需要独立的吃玩收藏测试服务。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        let password = app.secureTextFields["输入密码"]
        if password.waitForExistence(timeout: 4) {
            enter("saved-place-fixture-password", into: password)
            password.typeText("\n")
        }

        func openCollection() {
            tapWhenReady(app.tabBars.buttons["玩转"], in: app)
            tapWhenReady(app.buttons["home-entry-好吃加好玩"], in: app)
            XCTAssertTrue(app.navigationBars["好吃加好玩"].waitForExistence(timeout: 8))
        }
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let food = app.buttons["play-place-category-restaurants"]
        let outings = app.buttons["play-place-category-outings"]
        let ranges = app.otherElements["play-outing-range-filter"]
        let nearby = ranges.buttons["重庆周边"]
        let away = ranges.buttons["出远门"]
        let search = app.textFields["play-place-search"]
        openCollection()
        XCTAssertTrue(app.staticTexts["Sample Noodle Shop"].waitForExistence(timeout: 8))
        XCTAssertTrue(search.isHittable)
        capture("Dining collection")
        tapWhenReady(outings, in: app)
        XCTAssertTrue(app.staticTexts["Riverfront Park"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["待分类"].exists)
        XCTAssertFalse(app.staticTexts["City Design Museum"].exists)
        XCTAssertFalse(app.staticTexts["Sample Noodle Shop"].exists)
        capture("Nearby and uncategorized outings")
        tapWhenReady(away, in: app)
        XCTAssertTrue(app.staticTexts["City Design Museum"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Riverfront Park"].exists)
        capture("Away outings")
        tapWhenReady(food, in: app)
        XCTAssertFalse(ranges.exists)
        XCTAssertTrue(app.staticTexts["Sample Noodle Shop"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        openCollection()
        tapWhenReady(outings, in: app)
        tapWhenReady(away, in: app)
        let name = "Test Walk " + UUID().uuidString.prefix(5)
        tapWhenReady(app.buttons["play-place-add"], in: app)
        let composer = app.navigationBars["新增地点"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["play-outing-editor-range"].label.contains("出远门"))
        XCTAssertFalse(composer.buttons["保存"].isEnabled)
        enter(name, into: app.textFields["play-place-name"])
        enter("Sunset walk", into: app.descendants(matching: .any)["play-place-recommendation"].firstMatch)
        tapWhenReady(composer.buttons["保存"], in: app)
        XCTAssertTrue(composer.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        openCollection()
        XCTAssertFalse(app.staticTexts[name].exists)
        tapWhenReady(outings, in: app)
        tapWhenReady(away, in: app)
        let card = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "play-place-item-", name
        )).firstMatch
        tapWhenReady(card, in: app)
        let detailName = app.staticTexts["play-place-detail-name"]
        XCTAssertTrue(detailName.waitForExistence(timeout: 5))
        XCTAssertEqual(detailName.label, name)
        XCTAssertTrue(app.staticTexts["推荐玩法"].exists)
        XCTAssertTrue(app.staticTexts["play-outing-detail-range"].label.contains("出远门"))
        tapWhenReady(app.buttons["play-place-edit"], in: app)
        let edit = app.navigationBars["编辑地点"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        let address = "Harbor Lane " + name.suffix(5)
        enter(address, into: app.textFields["play-place-location"])
        tapWhenReady(app.buttons["play-outing-editor-range"], in: app)
        tapWhenReady(app.buttons["重庆周边"], in: app)
        tapWhenReady(edit.buttons["保存"], in: app)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[address].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["play-outing-detail-range"].label.contains("重庆周边"))
        XCTAssertTrue(app.descendants(matching: .any)["play-place-open-map"].firstMatch.exists)
        capture("Outing detail")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        openCollection()
        tapWhenReady(outings, in: app)
        tapWhenReady(away, in: app)
        XCTAssertFalse(app.staticTexts[name].exists)
        tapWhenReady(nearby, in: app)
        enter(address, into: search)
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Riverfront Park"].exists)
        tapWhenReady(food, in: app)
        XCTAssertTrue(app.staticTexts["Sample Noodle Shop"].waitForExistence(timeout: 5))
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
        let sections = app.otherElements["work-sections"]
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
            tapWhenReady(app.otherElements["work-sections"].buttons["证件"], in: app)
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
                let preview = app.images.matching(NSPredicate(
                    format: "identifier == %@ AND label == %@", "work-credential-photo-preview", name
                )).firstMatch
                XCTAssertTrue(preview.waitForExistence(timeout: 12))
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
            tapWhenReady(app.otherElements["work-sections"].buttons["证件"], in: app)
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
        let preview = app.images.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "work-credential-photo-preview", "Imported photo"
        )).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["文件名"].exists)
        capture("Credential photo preview")
        savePhotoFromContextMenu(preview, in: app)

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

    func testGiftBoxesKeepSeparateOfflineLists() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        let suffix = UUID().uuidString.prefix(4)
        let elderGift = "Tea box " + suffix
        let partnerGift = "Rose letter " + suffix

        func openGifts() {
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
            tapWhenReady(app.tabBars.buttons["家庭"], in: app)
            if !app.navigationBars["礼物"].exists {
                tapWhenReady(app.buttons["home-entry-礼物"], in: app)
            }
            XCTAssertTrue(app.navigationBars["礼物"].waitForExistence(timeout: 6))
        }

        openGifts()
        let artwork = XCTAttachment(screenshot: app.screenshot())
        artwork.name = "Gift boxes"
        artwork.lifetime = .keepAlways
        add(artwork)
        for (recipient, title, gift, other) in [
            ("ELDERS", "送给长辈", elderGift, partnerGift),
            ("PARTNER", "送给恋人", partnerGift, elderGift),
        ] {
            tapWhenReady(app.buttons["gift-recipient-" + recipient], in: app)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 6))
            let addGift = app.buttons["gift-add"]
            XCTAssertTrue(addGift.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(addGift.frame.height, 44)
            tapWhenReady(addGift, in: app)
            enter(gift, into: app.textFields["gift-editor-name"])
            tapWhenReady(app.buttons["gift-editor-save"], in: app)
            XCTAssertTrue(app.staticTexts[gift].waitForExistence(timeout: 6))
            XCTAssertFalse(app.staticTexts[other].exists)
            app.navigationBars[title].buttons["BackButton"].tap()
        }
        app.terminate()
        openGifts()
        tapWhenReady(app.buttons["gift-recipient-PARTNER"], in: app)
        XCTAssertTrue(app.staticTexts[partnerGift].waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts[elderGift].exists)
        let letter = XCTAttachment(screenshot: app.screenshot())
        letter.name = "Gift letter"
        letter.lifetime = .keepAlways
        add(letter)
    }

    func testWeeklyChoresShowEveryRow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        if !app.navigationBars["家务"].exists {
            tapWhenReady(app.buttons["home-entry-家务"], in: app)
        }
        XCTAssertTrue(app.staticTexts["本周家务"].waitForExistence(timeout: 8))
        let fourthPending = app.buttons["chores-completion-weekly-open-4"]
        let completed = app.buttons["chores-completion-weekly-done"]
        for _ in 0..<3 where !completed.isHittable { app.swipeUp() }
        XCTAssertTrue(fourthPending.exists)
        XCTAssertTrue(fourthPending.label.hasPrefix("标记完成 "))
        XCTAssertTrue(completed.isHittable)
        XCTAssertTrue(completed.label.hasPrefix("撤销完成 "))
        XCTAssertFalse(app.staticTexts["还有 1 项待完成"].exists)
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

    func testIdeaAssetOfflineCaptureAndSync() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let thought = "Save this layout idea " + UUID().uuidString.prefix(4)

        func openIdeas(offline: Bool) {
            app.launchArguments = ["-metaself.offlineMode", offline ? "YES" : "NO"]
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["个人"].waitForExistence(timeout: 12))
            tapWhenReady(app.tabBars.buttons["个人"], in: app)
            if !app.navigationBars["想法资产"].exists {
                tapWhenReady(app.buttons["home-entry-想法资产"], in: app)
            }
            XCTAssertTrue(app.navigationBars["想法资产"].waitForExistence(timeout: 6))
        }

        openIdeas(offline: true)
        tapWhenReady(app.buttons["idea-asset-add"], in: app)
        let save = app.buttons["idea-asset-save"]
        XCTAssertTrue(save.exists)
        XCTAssertFalse(save.isEnabled)
        tapWhenReady(app.buttons["idea-asset-picker"], in: app)
        let photo = app.descendants(matching: .any).matching(NSPredicate(
            format: "label MATCHES %@", "(Photo|照片)[,，].*"
        )).firstMatch
        tapWhenReady(photo, in: app)
        let field = app.descendants(matching: .any).matching(identifier: "idea-asset-text").firstMatch
        tapWhenReady(field, in: app)
        field.typeText(thought)
        XCTAssertTrue(save.isEnabled)
        tapWhenReady(save, in: app)
        let card = app.buttons.matching(NSPredicate(format: "label == %@", String(thought))).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 6))

        app.terminate()
        openIdeas(offline: true)
        tapWhenReady(card, in: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "idea-photo-viewer").firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts[String(thought)].exists)

        app.terminate()
        openIdeas(offline: false)
        struct IdeaList: Decodable { struct Row: Decodable { let text: String }; let data: [Row] }
        let syncURL = try XCTUnwrap(URL(string: "http://127.0.0.1:33409/api/v1/simulator-test/idea-assets"))
        var uploaded = false
        for _ in 0..<20 {
            let (snapshot, _) = try await URLSession.shared.data(from: syncURL)
            if try JSONDecoder().decode(IdeaList.self, from: snapshot).data.contains(where: { $0.text == thought }) {
                uploaded = true
                break
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTAssertTrue(uploaded)
        XCTAssertTrue(card.exists)
        let gallery = XCTAttachment(screenshot: app.screenshot())
        gallery.name = "Idea asset gallery"
        gallery.lifetime = .keepAlways
        add(gallery)
    }

    func testKitchenQuickWontons() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "NO"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        if !app.navigationBars["厨房"].exists {
            tapWhenReady(app.buttons["home-entry-厨房"], in: app)
        }
        let preview = app.buttons["kitchen-easy-wonton-qa"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertTrue(preview.label.contains("10–15 分钟"))
        tapWhenReady(preview, in: app)
        XCTAssertTrue(app.navigationBars["冷冻红油抄手"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["kitchen-recipe-step-1"].isHittable)
        XCTAssertTrue(app.staticTexts["kitchen-recipe-step-2"].isHittable)
        let firstPage = XCTAttachment(screenshot: app.screenshot())
        firstPage.name = "Quick recipe"
        firstPage.lifetime = .keepAlways
        add(firstPage)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["kitchen-recipe-step-3"].isHittable)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "74°C")).firstMatch.isHittable)
        tapWhenReady(app.buttons["kitchen-edit-entry"], in: app)
        XCTAssertTrue(app.navigationBars["编辑"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["kitchen-duration"].value as? String, "约 10–15 分钟")
        XCTAssertTrue(app.buttons["添加用料组"].exists)
        let addStep = app.buttons["添加步骤"]
        for _ in 0..<4 where !addStep.isHittable {
            app.swipeUp()
        }
        tapWhenReady(addStep, in: app)
        XCTAssertTrue(app.textFields["步骤名称"].firstMatch.exists)
        tapWhenReady(app.buttons["取消"], in: app)
        tapWhenReady(app.buttons["放弃修改"], in: app)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        tapWhenReady(app.buttons["全部简单做菜谱"], in: app)
        tapWhenReady(app.buttons["kitchen-entry-legacy-qa"], in: app)
        XCTAssertTrue(app.staticTexts["原材料"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["洗净后大火翻炒。"].exists)

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 12))
        tapWhenReady(app.tabBars.buttons["家庭"], in: app)
        if !app.navigationBars["厨房"].exists {
            tapWhenReady(app.buttons["home-entry-厨房"], in: app)
        }
        tapWhenReady(preview, in: app)
        XCTAssertTrue(app.staticTexts["kitchen-recipe-step-1"].waitForExistence(timeout: 5))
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
        let records = app.otherElements["body-record-sections"]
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

    func testFinanceAllocationShowsLayersWithoutExpandingMetrics() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-finance.amounts.visible", "NO"]
        app.launch()
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        let entry = app.buttons["home-entry-财商"]

        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }

        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        capture("Finance entrance")
        tapWhenReady(entry, in: app)
        XCTAssertTrue(app.navigationBars["财商"].waitForExistence(timeout: 8))

        let current = app.buttons["finance-allocation-cash"]
        let visibleLayer = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true"),
            object: current
        )
        XCTAssertEqual(XCTWaiter.wait(for: [visibleLayer], timeout: 12), .completed, current.debugDescription)
        XCTAssertEqual(current.value as? String, "占比已隐藏")
        tapWhenReady(app.otherElements["finance-allocation-mode"].buttons["理想"], in: app)
        let riskLayer = app.buttons["finance-allocation-satellite"]
        XCTAssertTrue((riskLayer.value as? String)?.contains("%") == true)
        capture("Finance allocation targets")
        tapWhenReady(riskLayer, in: app)
        XCTAssertTrue(riskLayer.isSelected)

        tapWhenReady(app.otherElements["finance-allocation-mode"].buttons["当前"], in: app)
        tapWhenReady(app.buttons["finance-allocation-review"], in: app)
        XCTAssertTrue(app.navigationBars["配置检查"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["现金下限"].exists)

        app.terminate()
        app.launchArguments = ["-finance.amounts.visible", "YES"]
        app.launch()
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        tapWhenReady(entry, in: app)
        let shownShares = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true AND value != %@", "占比已隐藏"),
            object: current
        )
        XCTAssertEqual(XCTWaiter.wait(for: [shownShares], timeout: 12), .completed)
        let share = current.value as? String
        XCTAssertTrue(share == "—" || share?.contains("%") == true)
    }

    func testFinanceOverseasUsesTwoAccountsWithHoldingsInsideSchwab() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let overseasNav = app.navigationBars["海外资产"]

        func openOverseas(amountsVisible: Bool) {
            openFinanceDetailTestHome(in: app, amountsVisible: amountsVisible)
            openFinanceRegion("overseas", in: app)
            XCTAssertTrue(overseasNav.waitForExistence(timeout: 8))
        }

        openOverseas(amountsVisible: false)
        let hkCard = app.buttons["finance-holding-HK_CARD"]
        let schwab = app.staticTexts["finance-overseas-schwab"]
        XCTAssertTrue(hkCard.waitForExistence(timeout: 8))
        XCTAssertTrue(schwab.waitForExistence(timeout: 5))
        XCTAssertLessThan(hkCard.frame.maxY, schwab.frame.minY)
        XCTAssertFalse(app.staticTexts["科技防守层"].exists)
        XCTAssertFalse(app.staticTexts["消费防守层"].exists)
        XCTAssertTrue(hkCard.label.contains("金额已隐藏"))
        XCTAssertFalse(hkCard.label.contains("%"))

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Overseas accounts"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: hkCard)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        hkCard.tap()
        XCTAssertTrue(app.navigationBars["港卡"].waitForExistence(timeout: 5))
        app.navigationBars["港卡"].buttons.firstMatch.tap()

        let qqq = app.buttons["finance-holding-SCHWAB_QQQ"]
        tapWhenReady(qqq, in: app)
        XCTAssertTrue(app.navigationBars["QQQ"].waitForExistence(timeout: 5))

        openOverseas(amountsVisible: true)
        XCTAssertTrue(schwab.waitForExistence(timeout: 8))
        XCTAssertFalse(hkCard.label.contains("金额已隐藏"))
        let accountShares = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "占海外"))
        if accountShares.count != 0 {
            XCTAssertEqual(accountShares.count, 2)
        }
    }

    func testFinanceDomesticAndReviewUseDetailCards() {
        continueAfterFailure = false
        let app = XCUIApplication()
        openFinanceDetailTestHome(in: app, amountsVisible: false)
        openFinanceRegion("domestic", in: app)
        let domestic = app.navigationBars["国内资产"]
        XCTAssertTrue(domestic.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["finance-detail-domestic"].waitForExistence(timeout: 5))
        let gold = app.buttons["finance-holding-GOLD"]
        XCTAssertTrue(gold.waitForExistence(timeout: 5))
        XCTAssertTrue(gold.label.contains("金额已隐藏"))
        captureFinanceDetail("Domestic holdings", in: app)
        domestic.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["财商"].waitForExistence(timeout: 8))

        let review = app.buttons["finance-allocation-review"]
        let reviewNav = app.navigationBars["配置检查"]
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        for _ in 0..<8 {
            if reviewNav.exists { break }
            if review.exists && review.isHittable {
                review.tap()
                break
            }
            from.press(forDuration: 0.04, thenDragTo: to)
        }
        XCTAssertTrue(reviewNav.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["finance-detail-basis"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["finance-detail-basis"].label, "策略资金")
        XCTAssertTrue(app.staticTexts["现金下限"].exists)
        XCTAssertTrue(app.staticTexts["高波动层"].exists)
        captureFinanceDetail("Allocation review", in: app)
    }

    private func openFinanceDetailTestHome(in app: XCUIApplication, amountsVisible: Bool) {
        app.launchArguments = ["-finance.amounts.visible", amountsVisible ? "YES" : "NO"]
        app.terminate()
        app.launch()
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        let finance = app.navigationBars["财商"]
        let entry = app.buttons["home-entry-财商"]
        for _ in 0..<5 {
            if finance.exists { return }
            if entry.exists && entry.isHittable {
                entry.tap()
                XCTAssertTrue(finance.waitForExistence(timeout: 5))
                return
            }
            let back = app.navigationBars.descendants(matching: .button).matching(identifier: "BackButton").firstMatch
            if back.waitForExistence(timeout: 2) && back.isHittable { back.tap() }
        }
        XCTFail("未返回财商首页")
    }

    private func openFinanceRegion(_ id: String, in app: XCUIApplication) {
        let region = app.buttons["finance-region-" + id]
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.75))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.35))
        for _ in 0..<8 {
            let nav = app.navigationBars.firstMatch
            if nav.exists && nav.identifier != "财商" {
                let back = nav.buttons["BackButton"]
                if back.exists && back.isHittable { back.tap() }
                continue
            }
            if region.exists && region.isHittable {
                region.tap()
                return
            }
            from.press(forDuration: 0.04, thenDragTo: to)
        }
        XCTFail("未找到地区资产入口 " + id)
    }

    private func captureFinanceDetail(_ name: String, in app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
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

    func testHalfLedgerCashFlowAndOfflineRestart() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "YES", "-finance.amounts.visible", "YES"]

        func openLedger() {
            tapWhenReady(app.tabBars.buttons["玩转"], in: app)
            tapWhenReady(app.buttons["home-entry-财商"], in: app)
            tapWhenReady(app.otherElements["finance-sections"].buttons["消费"], in: app)
            XCTAssertTrue(app.buttons["ledger-add"].waitForExistence(timeout: 8))
        }

        func add(_ type: String, amount: String, category: Bool = false) {
            tapWhenReady(app.buttons["ledger-add"], in: app)
            if type != "支出" { tapWhenReady(app.otherElements["ledger-entry-kind"].buttons[type], in: app) }
            let field = app.textFields["ledger-entry-amount"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            enter(amount, into: field)
            if category { tapWhenReady(app.buttons["ledger-category-FOOD"], in: app) }
            tapWhenReady(app.buttons["ledger-entry-save"], in: app)
            XCTAssertTrue(app.navigationBars["新增账单"].waitForNonExistence(timeout: 8))
        }

        func capture(_ title: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = title
            shot.lifetime = .keepAlways
            self.add(shot)
        }

        app.launch()
        openLedger()
        add("收入", amount: "15000")
        add("支出", amount: "2680", category: true)
        tapWhenReady(app.buttons["ledger-confirm-savings"], in: app)
        XCTAssertTrue(app.otherElements["ledger-entry-kind"].buttons["转账"].isSelected)
        tapWhenReady(app.buttons["ledger-entry-save"], in: app)
        XCTAssertTrue(app.navigationBars["新增账单"].waitForNonExistence(timeout: 6))
        app.terminate()

        app.launch()
        openLedger()
        XCTAssertTrue(app.staticTexts["本月储蓄目标已达成"].exists)
        capture("半存总览")
        tapWhenReady(app.buttons["ledger-tab-统计"], in: app)
        XCTAssertTrue(app.staticTexts["消费统计"].waitForExistence(timeout: 5))
        capture("半存月度统计")
        tapWhenReady(app.otherElements["ledger-period"].buttons["年度统计"], in: app)
        let foodButton = app.buttons["ledger-drill-FOOD"]
        XCTAssertTrue(foodButton.waitForExistence(timeout: 5))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.69))
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48))
        for _ in 0..<4 {
            if foodButton.frame.midY > app.frame.maxY - 125 {
                lower.press(forDuration: 0.05, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else if foodButton.frame.midY < 170 {
                upper.press(forDuration: 0.05, thenDragTo: lower, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else { break }
        }
        tapWhenReady(foodButton, in: app)
        let food = app.navigationBars["饮食"]
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "ledger-entry-")).firstMatch.exists)
        food.buttons.firstMatch.tap()
        tapWhenReady(app.buttons["ledger-tab-账单"], in: app)
        XCTAssertTrue(app.textFields["ledger-bill-search"].waitForExistence(timeout: 5))
        capture("半存账单")
        tapWhenReady(app.buttons["ledger-tab-资产"], in: app)
        XCTAssertTrue(app.staticTexts["累计储蓄增长"].waitForExistence(timeout: 5))
        capture("半存资产")

        app.terminate()
        app.launchArguments = ["-metaself.offlineMode", "NO", "-finance.amounts.visible", "YES"]
        app.launch()
        openLedger()
        XCTAssertTrue(app.staticTexts["本月储蓄目标已达成"].exists)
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
        for _ in 0..<6 where !app.otherElements["finance-sections"].isHittable { app.swipeDown() }
        tapWhenReady(app.otherElements["finance-sections"].buttons["计划"], in: app)
        tapWhenReady(app.buttons["QQQ 买入计划"], in: app)
        XCTAssertTrue(app.navigationBars["QQQ 买入计划"].waitForExistence(timeout: 5))
        app.navigationBars["QQQ 买入计划"].buttons.firstMatch.tap()
        let plans = XCTAttachment(screenshot: app.screenshot())
        plans.name = "Finance plans"; plans.lifetime = .keepAlways; add(plans)
        tapWhenReady(app.otherElements["finance-sections"].buttons["消费"], in: app)
        tapWhenReady(app.buttons["历史大额消费"], in: app)
        XCTAssertTrue(app.buttons["新增大额消费"].waitForExistence(timeout: 5))
        let expenses = XCTAttachment(screenshot: app.screenshot())
        expenses.name = "Finance expenses"; expenses.lifetime = .keepAlways; add(expenses)
        tapWhenReady(app.buttons["新增大额消费"], in: app)
        XCTAssertTrue(app.navigationBars["新增大额消费"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["取消"], in: app)
        app.navigationBars["历史大额消费"].buttons.firstMatch.tap()
        tapWhenReady(app.otherElements["finance-sections"].buttons["资产"], in: app)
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
            ("玩转", [("财商", "财商"), ("全流程", "全流程")]),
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
        XCTAssertFalse(app.tabBars.buttons["音乐"].exists)
        let sections = [
            ("家庭", [("厨房", "厨房"), ("家务", "家务"), ("客服", "客服"), ("家庭资产", "家庭资产")]),
            ("玩转", [("财商", "财商"), ("全流程", "全流程"), ("英语", "旅行场景口语"), ("好吃加好玩", "好吃加好玩"), ("名言", "名言")]),
            ("个人", [("身体", "身体"), ("心态", "心态"), ("工作", "工作"), ("BC", "BC")])
        ]
        var referenceFrames: [CGRect] = []
        for (section, entries) in sections {
            tapWhenReady(app.tabBars.buttons[section], in: app)
            XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["home-entry-玩商"].exists)
            XCTAssertFalse(app.buttons["懒人世界"].exists)
            if section == "玩转" {
                XCTAssertFalse(app.buttons["home-entry-视频"].exists)
                let places = app.buttons["home-entry-好吃加好玩"].frame
                let quotes = app.buttons["home-entry-名言"].frame
                let workflow = app.buttons["home-entry-全流程"].frame
                XCTAssertEqual(places.minY, quotes.minY, accuracy: 1)
                XCTAssertEqual(places.height, workflow.height, accuracy: 1)
                XCTAssertEqual(places.width, workflow.width, accuracy: 1)
                XCTAssertGreaterThan(places.minY, workflow.maxY)
                XCTAssertGreaterThan(quotes.minX, places.maxX)
            }
            let frames = entries.prefix(3).map { app.buttons["home-entry-" + $0.0].frame }
            if referenceFrames.isEmpty {
                referenceFrames = frames
            } else {
                for (actual, expected) in zip(frames, referenceFrames) {
                    XCTAssertEqual(actual.minX, expected.minX, accuracy: 1, section)
                    XCTAssertEqual(actual.minY, expected.minY, accuracy: 1, section)
                    XCTAssertEqual(actual.width, expected.width, accuracy: 1, section)
                    XCTAssertEqual(actual.height, expected.height, accuracy: 1, section)
                }
            }
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Launchpad-" + section
            capture.lifetime = .keepAlways
            add(capture)
            for (entry, destination) in entries {
                let link = app.buttons["home-entry-" + entry]
                tapWhenReady(link, in: app)
                let bar = entry == "BC" ? app.navigationBars.firstMatch : app.navigationBars[destination]
                XCTAssertTrue(bar.waitForExistence(timeout: 8))
                XCTAssertLessThanOrEqual(bar.frame.height, 64, "\(entry) 应使用紧凑导航栏")
                if entry == "全流程" {
                    let sectionIDs = ["aiShowcase", "offline", "onlineChat"]
                    let expectedTitles = ["AI 展示面", "线下", "线上聊天"]
                    XCTAssertTrue(app.staticTexts["play-workflow-section-aiShowcase"].exists)
                    let workflow = XCTAttachment(screenshot: app.screenshot())
                    workflow.name = "Launchpad-destination-全流程"
                    workflow.lifetime = .keepAlways
                    add(workflow)
                    for (id, title) in zip(sectionIDs, expectedTitles) {
                        let tab = app.buttons["play-workflow-tab-" + id]
                        XCTAssertEqual(tab.label, title)
                        tapWhenReady(tab, in: app)
                        XCTAssertTrue(tab.isSelected)
                        if id == "offline" {
                            XCTAssertFalse(app.buttons["home-entry-穿搭"].exists)
                            XCTAssertTrue(app.buttons["home-entry-搭讪"].exists)
                        } else {
                            XCTAssertTrue(app.staticTexts["play-workflow-section-" + id].exists)
                        }
                    }
                }
                if ["厨房", "财商", "身体"].contains(entry) {
                    let detail = XCTAttachment(screenshot: app.screenshot())
                    detail.name = "Launchpad-destination-" + entry
                    detail.lifetime = .keepAlways
                    add(detail)
                }
                bar.buttons.firstMatch.tap()
                XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 5))
            }
        }
        tapWhenReady(app.buttons["home-settings"], in: app)
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        app.navigationBars["设置"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["home-entry-BC"].exists)
    }

    func testWardrobeFromPlayHomeOffline() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-metaself.offlineMode", "YES"]
        app.launch()
        if app.secureTextFields["输入密码"].waitForExistence(timeout: 3) {
            let file = "/tmp/metaself-ios-ui-password"
            guard let password = try? String(contentsOfFile: file, encoding: .utf8), !password.isEmpty else {
                throw XCTSkip("需要已登录的模拟器或本机临时测试凭据。")
            }
            enter(password.trimmingCharacters(in: .newlines), into: app.secureTextFields["输入密码"])
            tapWhenReady(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "登录")).firstMatch, in: app)
        }
        tapWhenReady(app.tabBars.buttons["玩转"], in: app)
        let wardrobe = app.buttons["home-entry-衣橱"]
        XCTAssertTrue(wardrobe.waitForExistence(timeout: 5))
        tapWhenReady(wardrobe, in: app)
        XCTAssertTrue(app.navigationBars["衣橱"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["wardrobe-tab-items"].isSelected)
        let filter = app.buttons["wardrobe-filter"]
        tapWhenReady(filter, in: app)
        tapWhenReady(app.buttons["鞋子"], in: app)
        XCTAssertTrue(filter.label.contains("鞋子"))
        tapWhenReady(app.buttons["wardrobe-add"], in: app)
        XCTAssertTrue(app.navigationBars["添加衣物"].exists)
        XCTAssertTrue(app.buttons["wardrobe-import-category"].label.contains("鞋子"))
        tapWhenReady(app.buttons["取消"], in: app)
        tapWhenReady(app.buttons["wardrobe-tab-guide"], in: app)
        XCTAssertFalse(app.buttons["outfit-season-spring"].exists)
        XCTAssertFalse(app.buttons["outfit-season-autumn"].exists)
        tapWhenReady(app.buttons["outfit-season-transitional"], in: app)
        tapWhenReady(app.buttons["outfit-transitional-look"], in: app)
        tapWhenReady(app.buttons["春日叠穿"], in: app)
        XCTAssertTrue(app.buttons["outfit-piece-top"].label.contains("橄榄绿工装夹克"))
        tapWhenReady(app.buttons["outfit-transitional-look"], in: app)
        tapWhenReady(app.buttons["秋日暖调"], in: app)
        XCTAssertTrue(app.buttons["outfit-piece-top"].label.contains("深咖麂皮夹克"))

        let looks = [
            ("summer", "象牙白亚麻混纺衬衫", "炭灰轻薄直筒裤", "深棕乐福鞋"),
            ("winter", "炭黑中款羽绒服", "暖灰直筒厚裤", "黑色厚底皮靴")
        ]
        for (season, top, trousers, shoes) in looks {
            let tab = app.buttons["outfit-season-" + season]
            tapWhenReady(tab, in: app)
            XCTAssertTrue(tab.isSelected)
            for (role, piece) in zip(["top", "trousers", "shoes"], [top, trousers, shoes]) {
                XCTAssertTrue(app.buttons["outfit-piece-" + role].label.contains(piece))
            }
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Outfit-" + season
            capture.lifetime = .keepAlways
            add(capture)
        }
        let shoe = app.buttons["outfit-piece-shoes"]
        tapWhenReady(shoe, in: app)
        XCTAssertTrue(shoe.isSelected)
        XCTAssertTrue(app.staticTexts["outfit-piece-advice"].label.contains("橡胶底"))
        for _ in 0..<5 where !app.staticTexts["配饰"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["帽子"].isHittable)
        XCTAssertTrue(app.staticTexts["配饰"].isHittable)
    }

    /// Run with an accessibility content size to verify the two-column layout becomes a list.
    func testHomeLaunchpadAccessibilityLayout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["家庭"].waitForExistence(timeout: 10))
        for (section, first, second) in [("家庭", "家务", "客服"), ("玩转", "全流程", "英语"), ("个人", "心态", "工作")] {
            tapWhenReady(app.tabBars.buttons[section], in: app)
            let firstLink = app.buttons["home-entry-" + first]
            let secondLink = app.buttons["home-entry-" + second]
            XCTAssertTrue(firstLink.waitForExistence(timeout: 5))
            XCTAssertTrue(secondLink.exists)
            XCTAssertEqual(firstLink.frame.minX, secondLink.frame.minX, accuracy: 1)
            XCTAssertGreaterThan(secondLink.frame.minY, firstLink.frame.maxY)
            XCTAssertGreaterThanOrEqual(firstLink.frame.height, 44)
            XCTAssertGreaterThanOrEqual(secondLink.frame.height, 44)
            if section == "玩转" {
                let places = app.buttons["home-entry-好吃加好玩"].frame
                let quotes = app.buttons["home-entry-名言"].frame
                XCTAssertEqual(places.minX, quotes.minX, accuracy: 1)
                XCTAssertGreaterThan(quotes.minY, places.maxY)
            }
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
        let button = app.otherElements["work-sections"].buttons[title]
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
