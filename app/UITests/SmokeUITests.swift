import XCTest

final class SmokeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAllTabsRenderWithLiveData() throws {
        let app = XCUIApplication()
        let env = ProcessInfo.processInfo.environment
        if let url = env["WEATHER_URL"], let token = env["WEATHER_TOKEN"] {
            app.launchEnvironment["WEATHER_URL"] = url
            app.launchEnvironment["WEATHER_TOKEN"] = token
        }
        app.launch()

        let home = app.tabBars.buttons["Now"]
        XCTAssertTrue(home.waitForExistence(timeout: 25), "Now tab did not appear")
        Thread.sleep(forTimeInterval: 5)
        attach("01-home")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        attach("02-home-scrolled")

        let tabs = [("Forecast", "03-forecast"), ("History", "04-history"),
                    ("Alerts", "05-alerts"), ("Settings", "06-settings")]
        for (tab, shot) in tabs {
            let button = app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing tab \(tab)")
            button.tap()
            Thread.sleep(forTimeInterval: 3)
            attach(shot)
            if tab == "Forecast" || tab == "History" {
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
                attach(shot + "-mid")
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
                attach(shot + "-lower")
                if tab == "History" {
                    app.pinch(withScale: 3.0, velocity: 1.0)
                    Thread.sleep(forTimeInterval: 1)
                    attach(shot + "-zoomed")
                    let reset = app.buttons["Reset zoom"]
                    if reset.exists { reset.tap() }
                    Thread.sleep(forTimeInterval: 1)
                }
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
                attach(shot + "-charts")
            }
        }
    }

    private func attach(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
