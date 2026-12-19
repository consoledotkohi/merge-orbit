import XCTest

final class ConflictUITests: XCTestCase {
    @MainActor
    func testConflictingSaveAndDisconnect() {
        UserDefaults.standard.set(true, forKey: "DisableDiagnosticScreenshots")
        UserDefaults.standard.set(true, forKey: "DisableDiagnosticScreenRecordings")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        func visible(_ node: XCUIElement, _ stage: String) {
            XCTAssertTrue(node.waitForExistence(timeout: 12), stage)
        }
        func tap(_ label: String) {
            let button = app.buttons[label]
            visible(button, label)
            button.tap()
        }
        func control(_ action: String) {
            let done = expectation(description: action)
            URLSession.shared.dataTask(with: URL(string: "http://127.0.0.1:18781/qa/" + action)!) { _, response, _ in
                XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 204, action)
                done.fulfill()
            }.resume()
            wait(for: [done], timeout: 10)
        }
        var snapshots = 0
        func compareLocal(_ action: String) {
            tap("QA compare local data")
            snapshots += 1
            visible(app.staticTexts["QA snapshots: \(snapshots)"], "local snapshot recorded")
            control(action)
        }

        tap("새 계정 만들기")
        visible(app.buttons["서버에 저장"], "created")
        tap("서버에 저장")
        visible(app.staticTexts["서버에 저장했어요."], "initial save")
        compareLocal("baseline")
        control("seed")
        tap("서버에 저장")
        let overwrite = app.alerts["서버 저장을 덮어쓸까요?"]
        visible(overwrite, "overwrite alert")
        overwrite.buttons["취소"].tap()
        XCTAssertFalse(overwrite.exists, "cancelled")
        control("cancelled")
        compareLocal("unchanged")
        print("QA_PASS overwrite-cancel")

        tap("서버에 저장")
        visible(overwrite, "overwrite alert again")
        overwrite.buttons["덮어쓰기"].tap()
        visible(app.staticTexts["서버에 저장했어요."], "confirmed successful overwrite")
        control("confirmed")
        print("QA_PASS confirmed-overwrite")

        control("seed-race")
        tap("서버에 저장")
        visible(overwrite, "overwrite alert before race")
        control("race")
        overwrite.buttons["덮어쓰기"].tap()
        visible(app.staticTexts["다른 기기에서 먼저 저장했어요. 다시 확인해 주세요."], "409 message")
        control("conflict")
        compareLocal("unchanged")
        print("QA_PASS revision-409")

        app.terminate()
        app.launch()
        snapshots = 0
        visible(app.staticTexts["연결됨 · 서버 저장과 불러오기는 직접 눌러야 해요."], "link after relaunch")
        tap("서버에서 불러오기")
        let replace = app.alerts["이 기기의 진행을 바꿀까요?"]
        visible(replace, "authenticated fetch after relaunch")
        replace.buttons["취소"].tap()
        compareLocal("disconnect-baseline")
        tap("연결 해제")
        let disconnect = app.alerts["연결을 해제할까요?"]
        visible(disconnect, "disconnect confirmation")
        disconnect.buttons["연결 해제"].tap()
        visible(app.buttons["새 계정 만들기"], "unlinked")
        compareLocal("local-after-disconnect")
        control("disconnected")
        app.terminate()
        app.launch()
        visible(app.buttons["새 계정 만들기"], "unlinked after relaunch")
        XCTAssertFalse(app.buttons["서버에 저장"].exists)
        print("QA_PASS relaunch-disconnect")
    }
}
