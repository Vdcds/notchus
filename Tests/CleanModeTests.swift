// swiftc -parse-as-library Sources/Notchus/Services/CleanModeService.swift Tests/CleanModeTests.swift -o /tmp/cleanmode-tests && /tmp/cleanmode-tests
import Foundation

@main
struct CleanModeTests {
    static func main() async {
        await MainActor.run {
            precondition(CleanModeTarget.display.blacksOutDisplay && !CleanModeTarget.display.blocksKeyboard && !CleanModeTarget.display.blocksTrackpadClicks)
            precondition(!CleanModeTarget.keyboard.blacksOutDisplay && CleanModeTarget.keyboard.blocksKeyboard && !CleanModeTarget.keyboard.blocksTrackpadClicks)
            precondition(CleanModeTarget.wholeMac.blacksOutDisplay && CleanModeTarget.wholeMac.blocksKeyboard && CleanModeTarget.wholeMac.blocksTrackpadClicks)

            precondition(CleanModeService.formatClock(0) == "0:00")
            precondition(CleanModeService.formatClock(30) == "0:30")
            precondition(CleanModeService.formatClock(65) == "1:05")
            precondition(CleanModeService.formatClock(300) == "5:00")

            let svc = CleanModeService()
            svc.durationSeconds = 30
            svc.adjustDuration(by: -30)
            precondition(svc.durationSeconds == 15)
            svc.adjustDuration(by: 2000)
            precondition(svc.durationSeconds == 900)

            var events: [(Bool, CleanModeTarget?)] = []
            svc.onStateChanged = { active, target in
                events.append((active, target))
            }

            svc.start(target: .display, seconds: 45)
            precondition(svc.isActive && svc.activeTarget == .display)
            precondition(svc.remainingSeconds == 45 && svc.totalSeconds == 45)
            svc.extendActiveTimer(by: 30)
            precondition(svc.remainingSeconds == 75 && svc.totalSeconds == 75)
            svc.noteBlockedInput()
            precondition(svc.blockedEventsCount == 1)

            // Brief Esc tap should NOT unlock immediately
            svc.handleEscKeyDown(isRepeat: false)
            precondition(svc.isHoldingEsc && svc.isActive)
            svc.handleEscKeyUp()
            precondition(!svc.isHoldingEsc && svc.unlockHoldProgress == 0 && svc.isActive)

            svc.stop(playSound: false)
            precondition(!svc.isActive && svc.activeTarget == nil && svc.remainingSeconds == 0)
            precondition(events.count == 2 && events[0].0 == true && events[1].0 == false)
            print("All CleanMode tests passed!")
        }
    }
}
