import CoreGraphics
import Testing
@testable import TilerKit

@Suite("SnapEngine")
struct SnapEngineTests {
    let engine = SnapEngine()
    let laptop = Fixtures.laptop

    @Test("edges map to halves and maximize", arguments: [
        (CGPoint(x: 0, y: 500), SnapRegion.leftHalf),
        (CGPoint(x: 1511, y: 500), .rightHalf),
        (CGPoint(x: 700, y: 0), .maximize),
    ])
    func edges(point: CGPoint, region: SnapRegion) {
        #expect(engine.hit(at: point, in: laptop)?.region == region)
    }

    @Test("corners map to quarters from either adjoining edge", arguments: [
        (CGPoint(x: 0, y: 10), SnapRegion.topLeft),
        (CGPoint(x: 30, y: 0), .topLeft),
        (CGPoint(x: 1511, y: 40), .topRight),
        (CGPoint(x: 2, y: 970), .bottomLeft),
        (CGPoint(x: 1500, y: 981), .bottomRight),
    ])
    func corners(point: CGPoint, region: SnapRegion) {
        #expect(engine.hit(at: point, in: laptop)?.region == region)
    }

    @Test("bottom edge splits into thirds by default", arguments: [
        (CGPoint(x: 300, y: 981), SnapRegion.leftThird),
        (CGPoint(x: 756, y: 981), .centerThird),
        (CGPoint(x: 1200, y: 981), .rightThird),
    ])
    func bottomThirds(point: CGPoint, region: SnapRegion) {
        #expect(engine.hit(at: point, in: laptop)?.region == region)
    }

    @Test("no zone in the middle of the display")
    func middle() {
        #expect(engine.hit(at: CGPoint(x: 700, y: 500), in: laptop) == nil)
    }

    @Test("activation distance is respected")
    func distance() {
        var config = SnapConfiguration()
        config.activationDistance = 20
        let wide = SnapEngine(configuration: config)
        #expect(wide.hit(at: CGPoint(x: 18, y: 500), in: laptop)?.region == .leftHalf)
        #expect(engine.hit(at: CGPoint(x: 18, y: 500), in: laptop) == nil)
    }

    @Test("top and bottom edge behavior is configurable")
    func edgeActions() {
        var config = SnapConfiguration()
        config.topEdgeAction = .topHalf
        config.bottomEdgeAction = .bottomHalf
        let custom = SnapEngine(configuration: config)
        #expect(custom.hit(at: CGPoint(x: 700, y: 0), in: laptop)?.region == .topHalf)
        #expect(custom.hit(at: CGPoint(x: 700, y: 981), in: laptop)?.region == .bottomHalf)
        config.topEdgeAction = .none
        #expect(SnapEngine(configuration: config).hit(at: CGPoint(x: 700, y: 0), in: laptop) == nil)
    }

    @Test("disabling corners turns corners into edges; disabling edges keeps corners")
    func toggles() {
        var config = SnapConfiguration()
        config.cornerSnappingEnabled = false
        #expect(SnapEngine(configuration: config).hit(at: CGPoint(x: 0, y: 10), in: laptop)?.region == .leftHalf)
        config = SnapConfiguration()
        config.edgeSnappingEnabled = false
        let cornersOnly = SnapEngine(configuration: config)
        #expect(cornersOnly.hit(at: CGPoint(x: 0, y: 500), in: laptop) == nil)
        #expect(cornersOnly.hit(at: CGPoint(x: 0, y: 5), in: laptop)?.region == .topLeft)
    }

    @Test("candidate frame uses the visible frame (menu bar and Dock excluded)")
    func candidateFrame() throws {
        let candidate = try #require(engine.candidate(at: CGPoint(x: 0, y: 500), in: laptop))
        #expect(candidate.frame == CGRect(x: 0, y: 33, width: 756, height: 879))
        #expect(candidate.displayID == laptop.id)
    }

    @Test("works on a display with negative coordinates")
    func negativeDisplay() throws {
        let display = Fixtures.leftExternal
        let candidate = try #require(engine.candidate(at: CGPoint(x: -1, y: 700), in: display))
        #expect(candidate.region == .rightHalf)
        #expect(candidate.frame.maxX == 0)
        #expect(candidate.frame.minX == -1280)
    }

    @Test("on portrait displays the long sides carry thirds (rows) chosen by height")
    func portraitSideThirds() throws {
        let display = Fixtures.rightPortrait
        let top = try #require(engine.candidate(at: CGPoint(x: 1513, y: -600), in: display))
        #expect(top.region == .leftThird)
        #expect(top.frame.width == display.visibleFrame.width)
        #expect(abs(top.frame.height - display.visibleFrame.height / 3) <= 1)
        #expect(abs(top.frame.minY - display.visibleFrame.minY) <= 1, "top of the side edge gives the top row")

        let bottom = try #require(engine.candidate(at: CGPoint(x: 2951, y: 1500), in: display))
        #expect(bottom.region == .rightThird)
        #expect(abs(bottom.frame.maxY - display.visibleFrame.maxY) <= 1, "bottom of the side edge gives the bottom row")
    }

    @Test("on portrait displays the short bottom edge offers left and right halves")
    func portraitBottomHalves() throws {
        let display = Fixtures.rightPortrait
        #expect(engine.hit(at: CGPoint(x: 1700, y: 1759), in: display)?.region == .leftHalf)
        #expect(engine.hit(at: CGPoint(x: 2800, y: 1759), in: display)?.region == .rightHalf)
    }

    @Test("with orientation-following off, portrait displays behave like landscape")
    func portraitFixedOrientation() throws {
        var config = SnapConfiguration()
        config.thirdsFollowOrientation = false
        let display = Fixtures.rightPortrait
        let fixed = try #require(SnapEngine(configuration: config).candidate(at: CGPoint(x: 1700, y: 1759), in: display))
        #expect(fixed.region == .leftThird)
        #expect(abs(fixed.frame.width - display.visibleFrame.width / 3) <= 1)
    }

    @Test("moving from a side third into the middle widens to two thirds on that side")
    func stickyTwoThirds() {
        let center = CGPoint(x: 756, y: 981)
        #expect(engine.hit(at: center, in: laptop)?.region == .centerThird)
        #expect(engine.hit(at: center, in: laptop, prior: .leftThird)?.region == .leftTwoThirds)
        #expect(engine.hit(at: center, in: laptop, prior: .leftTwoThirds)?.region == .leftTwoThirds)
        #expect(engine.hit(at: center, in: laptop, prior: .rightThird)?.region == .rightTwoThirds)
        #expect(engine.hit(at: CGPoint(x: 200, y: 981), in: laptop, prior: .leftTwoThirds)?.region == .leftThird)
    }

    @Test("every region lies within the unit square")
    func regionsValid() {
        for region in SnapRegion.allCases {
            #expect(region.unitRect.isWithinUnitSquare, "\(region)")
            #expect(region.unitRect(portrait: true).isWithinUnitSquare, "\(region)")
        }
    }
}

@Suite("SmartSnapAdvisor")
struct SmartSnapTests {
    let display = Fixtures.laptop
    let engine = SnapEngine()

    private func leftCandidate() throws -> SnapCandidate {
        try #require(engine.candidate(at: CGPoint(x: 0, y: 500), in: display))
    }

    @Test("suggests the complement of a right-side neighbour")
    func complement() throws {
        let visible = display.visibleFrame
        let neighbour = CGRect(x: visible.minX + visible.width * 0.6, y: visible.minY, width: visible.width * 0.4, height: visible.height)
        let refined = SmartSnapAdvisor.refine(try leftCandidate(), visibleFrame: visible, neighbours: [neighbour])
        #expect(refined.isSmartSuggestion)
        #expect(abs(refined.frame.maxX - neighbour.minX) <= 1)
        #expect(refined.title == "Left 60%")
    }

    @Test("respects the configured gap")
    func gap() throws {
        let visible = display.visibleFrame
        let neighbour = WindowGeometry.frame(for: UnitRect(x: 0.7, y: 0, width: 0.3, height: 1), in: visible, gap: 10, margin: 8)
        let candidate = try #require(engine.candidate(at: CGPoint(x: 0, y: 500), in: display, gap: 10, margin: 8))
        let refined = SmartSnapAdvisor.refine(candidate, visibleFrame: visible, neighbours: [neighbour], gap: 10, margin: 8)
        #expect(abs((neighbour.minX - refined.frame.maxX) - 10) <= 1)
    }

    @Test("ignores neighbours that do not span the full height")
    func partialHeight() throws {
        let visible = display.visibleFrame
        let neighbour = CGRect(x: visible.width * 0.6, y: visible.minY, width: visible.width * 0.4, height: visible.height / 2)
        let refined = SmartSnapAdvisor.refine(try leftCandidate(), visibleFrame: visible, neighbours: [neighbour])
        #expect(!refined.isSmartSuggestion)
    }

    @Test("ignores neighbours not touching the opposite edge")
    func floating() throws {
        let visible = display.visibleFrame
        let neighbour = CGRect(x: visible.width * 0.5, y: visible.minY, width: visible.width * 0.3, height: visible.height)
        let refined = SmartSnapAdvisor.refine(try leftCandidate(), visibleFrame: visible, neighbours: [neighbour])
        #expect(!refined.isSmartSuggestion)
    }

    @Test("keeps a plain half when the neighbour is already a half")
    func alreadyHalf() throws {
        let visible = display.visibleFrame
        let neighbour = WindowGeometry.frame(for: SnapRegion.rightHalf.unitRect, in: visible)
        let refined = SmartSnapAdvisor.refine(try leftCandidate(), visibleFrame: visible, neighbours: [neighbour])
        #expect(!refined.isSmartSuggestion)
    }

    @Test("never refines non-half regions")
    func onlyHalves() throws {
        let corner = try #require(engine.candidate(at: CGPoint(x: 0, y: 5), in: display))
        let neighbour = CGRect(x: 900, y: 33, width: 612, height: 879)
        #expect(SmartSnapAdvisor.refine(corner, visibleFrame: display.visibleFrame, neighbours: [neighbour]) == corner)
    }
}
