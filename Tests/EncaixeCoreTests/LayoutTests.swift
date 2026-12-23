import XCTest
@testable import EncaixeCore

final class LayoutTests: XCTestCase {
    let area = CGRect(x: 0, y: 25, width: 1440, height: 875)
    let win = CGRect(x: 100, y: 100, width: 600, height: 400)

    func f(_ a: WindowAction, step: Int = 0, gap: CGFloat = 0) -> CGRect {
        Layout.frame(for: a, window: win, area: area, step: step, gap: gap)!
    }

    func testHalvesTileWithoutSeams() {
        XCTAssertEqual(f(.leftHalf), CGRect(x: 0, y: 25, width: 720, height: 875))
        XCTAssertEqual(f(.leftHalf).maxX, f(.rightHalf).minX)
        XCTAssertEqual(f(.topHalf).maxY, f(.bottomHalf).minY)
        XCTAssertEqual(f(.bottomHalf).maxY, area.maxY)
    }

    func testThirdsAndCornersCoverArea() {
        XCTAssertEqual(f(.firstThird).maxX, f(.centerThird).minX)
        XCTAssertEqual(f(.centerThird).maxX, f(.lastThird).minX)
        XCTAssertEqual(f(.lastThird).maxX, area.maxX)
        XCTAssertEqual(f(.topLeft).union(f(.bottomRight)), area)
    }

    func testRepeatCyclesAndWraps() {
        XCTAssertEqual(f(.rightHalf, step: 1).width, 960)
        XCTAssertEqual(f(.rightHalf, step: 2).width, 480)
        XCTAssertEqual(f(.rightHalf, step: 2).maxX, area.maxX)
        XCTAssertEqual(f(.rightHalf, step: 3), f(.rightHalf))
    }

    func testGapIsEqualOutsideAndBetween() {
        let l = f(.leftHalf, gap: 10), r = f(.rightHalf, gap: 10)
        XCTAssertEqual(l.minX, 10)
        XCTAssertEqual(r.minX - l.maxX, 10)
        XCTAssertEqual(area.maxX - r.maxX, 10)
    }

    func testResizeStaysInsideArea() {
        var w = win
        for _ in 0..<40 { w = Layout.frame(for: .larger, window: w, area: area)! }
        XCTAssertEqual(w, area)
        for _ in 0..<40 { w = Layout.frame(for: .smaller, window: w, area: area)! }
        XCTAssertEqual(w.size, Layout.minimumSize)
        XCTAssertTrue(area.contains(w))
    }

    func testMoveBetweenDisplaysKeepsProportions() {
        let other = CGRect(x: -2560, y: -300, width: 2560, height: 1400)
        XCTAssertEqual(Layout.move(f(.rightHalf), from: area, to: other),
                       CGRect(x: -1280, y: -300, width: 1280, height: 1400))
    }

    func testMosaicsCoverAreaWithoutOverlap() {
        XCTAssertEqual(Set(Mosaic.all.map(\.id)).count, Mosaic.all.count)
        for m in Mosaic.all {
            let frames = m.frames(in: area, gap: 0)
            XCTAssertEqual(frames.reduce(0) { $0 + $1.width * $1.height }, area.width * area.height, m.id)
            for (i, a) in frames.enumerated() {
                XCTAssertTrue(area.contains(a), m.id)
                for b in frames[(i + 1)...] {
                    let o = a.intersection(b)
                    XCTAssertTrue(o.isNull || o.width * o.height == 0, m.id)
                }
            }
        }
    }

    func testMosaicZoneUnderPointer() {
        let m = Mosaic.named("half-stack")!
        func zone(_ x: CGFloat, _ y: CGFloat) -> CGRect { m.frames(in: area, gap: 0)[m.zoneIndex(at: CGPoint(x: x, y: y), in: area)] }
        XCTAssertEqual(zone(300, 500), f(.leftHalf))
        XCTAssertEqual(zone(1200, 200), f(.topRight))
        XCTAssertEqual(zone(1200, 800), f(.bottomRight))
        XCTAssertEqual(zone(1200, 0), f(.topRight))     // sobre a barra de menus
        XCTAssertEqual(zone(1440, 2000), f(.bottomRight))
    }

    func testDragDetector() {
        var moved = DragDetector(start: win)
        moved.update(win.offsetBy(dx: 4, dy: 0))
        XCTAssertEqual(moved.state, .undecided)
        moved.update(win.offsetBy(dx: 30, dy: 0))
        XCTAssertEqual(moved.state, .moving)

        var resized = DragDetector(start: win)
        resized.update(CGRect(x: 60, y: 100, width: 640, height: 400))
        XCTAssertEqual(resized.state, .notMoving)

        var selecting = DragDetector(start: win)
        for _ in 0..<DragDetector.maxUnchanged { selecting.update(win) }
        XCTAssertEqual(selecting.state, .notMoving)
    }

    func testFlipIsItsOwnInverse() {
        XCTAssertEqual(Layout.flip(Layout.flip(win, primaryHeight: 900), primaryHeight: 900), win)
    }

    func testSnapZones() {
        let s = CGRect(x: 0, y: 0, width: 1440, height: 900)
        func snap(_ x: CGFloat, _ y: CGFloat) -> WindowAction? { Layout.snapAction(at: CGPoint(x: x, y: y), screen: s) }
        XCTAssertNil(snap(720, 450))
        XCTAssertNil(snap(60, 60))
        XCTAssertEqual(snap(0, 450), .leftHalf)
        XCTAssertEqual(snap(1439, 450), .rightHalf)
        XCTAssertEqual(snap(720, 0), .maximize)
        XCTAssertEqual(snap(0, 0), .topLeft)
        XCTAssertEqual(snap(1439, 899), .bottomRight)
        XCTAssertEqual(snap(720, 899), .centerThird)
    }

    func testEveryActionIsInExactlyOneGroup() {
        let grouped = WindowAction.groups.flatMap { $0 }
        XCTAssertEqual(grouped.count, WindowAction.allCases.count)
        XCTAssertEqual(Set(grouped), Set(WindowAction.allCases))
    }
}
