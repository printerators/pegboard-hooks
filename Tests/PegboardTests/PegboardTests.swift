import Cadova
import Foundation
import Testing
@testable import Pegboard

// The holders are hung on a model of the board, in the coordinates they're drawn in: a slab with the slots or holes
// cut in every column, along the whole slab, lined up with the holder's tabs as they sit once it hangs. A Skådis
// holder's bar rests on its slot's round bottom, and a pegboard peg on the bottom of its hole. The tests then check the
// holder overlaps none of the board, can't be pulled off, and for Skådis, that it lifts out through the slot. A tab
// resting on a hole touches it along a curve, where the facets of the two round surfaces would cross by slivers, so the
// holes sit 0.02 lower than that.
private let rest = 0.02

private func boardModel(_ m: Mount, width: Double) -> any Geometry3D {
    let b = m.board
    let slab = Box(x: b.thickness, y: 200, z: width + 160).translated(x: -b.thickness, y: -140, z: -80)
    let first = m.columns(width: width)[0]
    let columns = (-3...Int(width / m.columnSpacing) + 3).map { first + Double($0) * m.columnSpacing }
    if b == .skadis {
        let w = Board.skadisSlotWidth, h = Board.skadisSlotHeight, bottom = -m.barRest - rest
        return slab.subtracting {
            for z in columns { for y in [bottom, bottom - b.pitch] {
                stadiumRod(width: w, bottom: y, top: y + h, from: -b.thickness - 1, to: 1).translated(z: z - w / 2)
            } }
        }
    }
    return slab.subtracting {
        for z in columns { for y in [m.clearance / 2 - rest, -b.pitch + m.clearance / 2 - rest] {
            Cylinder(diameter: b.holeDiameter, height: b.thickness + 2).rotated(y: -90°).translated(x: 1, y: y, z: z)
        } }
    }
}

/// A holder ready to hang: its geometry, and what the board model needs to know about it. Made from a concrete holder
/// type through `hung`, so the tests never need an `any Holder`.
private struct Hung: Sendable {
    var geometry: any Geometry3D
    var mount: Mount
    var width: Double
}
private func hung<H: Holder>(_ holder: H) -> Hung { Hung(geometry: holder, mount: holder.mount, width: holder.width) }

private func overlap(_ holder: Hung, moved offset: Vector3D = .zero) async throws -> Double {
    let both = holder.geometry.translated(offset).intersecting(boardModel(holder.mount, width: holder.width))
    return try await ModelFileGenerator.evaluate(environment: { _ in }) { e in await e.measurements(of: both).volume }
}

private let boards = Board.allCases
private func holders(_ m: Mount) -> [(String, Hung)] {
    [
        ("hook", hung(Hook(mount: m, reach: 40, lipHeight: 12, thickness: 6, prongs: 2, prongWidth: 12, prongSpacing: 30))),
        ("tool holder", hung(ToolHolder(mount: m, holeDiameter: 10, holes: 5, wall: 3, shelfThickness: 10, setback: 6))),
        ("shelf", hung(Shelf(mount: m, depth: 60, width: 80, thickness: 4, lipHeight: 10, sides: true))),
        ("fit test", hung(FitTest(mount: m))),
    ]
}

@Test(arguments: boards)
private func `every holder hangs on the board, is one solid and stands flat on its bottom`(board: Board) async throws {
    let m = Mount(board: board, clearance: 0.4)
    for (name, holder) in holders(m) {
        let shape = holder.geometry, upright = holder.geometry.standingUp(), middle = -holder.width / 2
        let (pieces, bounds, floor) = try await ModelFileGenerator.evaluate(environment: { _ in }) { e in
            // Standing up, from below the middle of the plate a ray up meets the bottom first
            (await e.components(of: shape).count, await e.bounds(of: upright),
             await e.surfaces(of: upright, from: Vector3D(2, middle, m.bottom - 10), in: .positiveZ).first?.position.z)
        }
        #expect(pieces == 1, "\(name) on \(board) is \(pieces) pieces")
        #expect(abs((bounds?.minimum.z ?? 0) - m.bottom) < 0.01, "\(name) on \(board): its lowest point is the plate's bottom, \(m.bottom)")
        #expect(abs((floor ?? 0) - m.bottom) < 0.01, "\(name) on \(board) stands on a flat bottom")
        let inside = try await overlap(holder)
        #expect(inside < 0.01, "\(name) on \(board) overlaps the board by \(inside) mm³")
    }
}

/// Pulled straight towards you, a holder gets stuck: on Skådis the tab's leg meets the board at once, on pegboard the
/// hook's tip does within a few millimetres.
@Test(arguments: boards)
private func `a holder can't be pulled straight off the board`(board: Board) async throws {
    let m = Mount(board: board, clearance: 0.4)
    var stuck: Double? = nil
    for x in stride(from: 1.0, through: 20, by: 1) where stuck == nil {
        if try await overlap(hung(FitTest(mount: m)), moved: Vector3D(x, 0, 0)) > 0.5 { stuck = x }
    }
    #expect(stuck != nil, "\(board): pulled 20 mm straight out, it never meets the board")
    if board == .skadis { #expect(stuck == 1) }
}

/// The pegboard hook, worked out by hand for 1/4" pegboard and a 0.4 clearance: the rod is 6.35 - 0.4 = 5.95, so its
/// radius is 2.975, which makes the hook the reference holder's size: its tip's back is 6.35 + 5.55 = 11.9 behind the
/// board's front and its top 6.98 above the rod's centre, above the plate's top at 2.975 + 3 = 5.975.
@Test func `the pegboard hook has the reference size`() async throws {
    let m = Mount(board: .pegboardQuarter, clearance: 0.4)
    let box = try #require(try await ModelFileGenerator.evaluate(environment: { _ in }) { e in await e.bounds(of: FitTest(mount: m)) })
    #expect(abs(box.minimum.x + 11.9) < 0.05, "\(box.minimum.x)")
    #expect(abs(box.maximum.y - 6.98) < 0.05, "\(box.maximum.y)")
}

/// The tabs go in every column of holes the plate covers, centred on it. Skådis columns are 40 apart, pegboard ones
/// 25.4. Worked out by hand, with a 0.4 clearance:
///   a 12 mm hook: one tab, in the middle, at 6
///   an 80 mm Skådis shelf: (80 - 4.6) / 40 = 1.9, so 2 tabs, 20 either side of the middle: at 20 and 60
///   an 80 mm shelf on 1/4" pegboard: (80 - 5.95) / 25.4 = 2.9, so 3 pegs: at 14.6, 40 and 65.4
/// From behind, a ray towards the board at each meets the tab's back, and between them it meets nothing but the plate.
@Test(arguments: [(Board.skadis, 12.0, [6.0]), (.skadis, 80, [20, 60]), (.pegboardQuarter, 80, [14.6, 40, 65.4]), (.pegboardEighth, 12, [6])])
private func `tabs go in every column, centred`(board: Board, width: Double, expected: [Double]) async throws {
    let m = Mount(board: board, clearance: 0.4)
    let columns = m.columns(width: width)
    #expect(columns.count == expected.count && zip(columns, expected).allSatisfy { abs($0 - $1) < 0.01 }, "\(columns)")
    let shelf = Shelf(mount: m, depth: 40, width: width, thickness: 4, lipHeight: 8, sides: false)
    let y = board == .skadis ? Mount.barHeight / 2 : 0
    let (onTabs, between) = try await ModelFileGenerator.evaluate(environment: { _ in }) { e in
        var onTabs: [Double?] = []
        for z in expected { onTabs.append(await e.surfaces(of: shelf, from: Vector3D(-30, y, z), in: .positiveX).first?.position.x) }
        let between = expected.count > 1 ? await e.surfaces(of: shelf, from: Vector3D(-30, y, (expected[0] + expected[1]) / 2), in: .positiveX).first?.position.x : 0
        return (onTabs, between)
    }
    for x in onTabs { #expect((x ?? 0) < -board.thickness, "a tab reaches behind the board: \(String(describing: x))") }
    #expect(abs((between ?? -1)) < 0.01, "between the tabs only the plate, at x = 0: \(String(describing: between))")
}

/// Skådis, clearance 0.4, worked out by hand:
///   tab 5 - 0.4 = 4.6 wide; its bar rests 2.5 - √(2.5² - 2.3²) = 1.52 above the slot's lowest point
///   plate from 6 + 3 = 9 down to -1.52 - 40 - 3 = -44.52
///   behind the board: 5 + 0.4 gap and a 4.5 leg, so the tab reaches x = -9.9
///   the hook reaches from the plate's front at 4 out to 44, and two 12 mm hooks 30 apart make it 42 wide
@Test func `the hook has the calculated size`() async throws {
    let m = Mount(board: .skadis, clearance: 0.4)
    #expect(abs(m.barRest - 1.5203) < 0.001)
    let hook = Hook(mount: m, reach: 40, lipHeight: 12, thickness: 6, prongs: 2, prongWidth: 12, prongSpacing: 30)
    let box = try #require(try await ModelFileGenerator.evaluate(environment: { _ in }) { e in await e.bounds(of: hook) })
    #expect(abs(box.minimum.x + 9.9) < 0.01 && abs(box.maximum.x - 44) < 0.01)
    #expect(abs(box.minimum.y + 44.52) < 0.01 && abs(box.maximum.y - 9) < 0.01)
    #expect(abs(box.size.z - 42) < 0.01)
}

/// Five 10 mm holes with 3 mm walls: 5 x 13 + 3 = 68 wide. Each goes right through the shelf: a ray up through a
/// hole's centre meets nothing, and across the holes at the shelf's middle each is 10 wide.
@Test func `the tool holder's holes go through`() async throws {
    let m = Mount(board: .skadis, clearance: 0.4)
    let tools = ToolHolder(mount: m, holeDiameter: 10, holes: 5, wall: 3, shelfThickness: 10, setback: 6)
    #expect(abs(tools.width - 68) < 0.001)
    let (through, across) = try await ModelFileGenerator.evaluate(environment: { _ in }) { e in
        (
            await e.surfaces(of: tools, from: Vector3D(tools.holeX, m.bottom - 5, tools.holeZ(0)), in: .positiveY).count,
            await e.surfaces(of: tools, from: Vector3D(tools.holeX, m.bottom + 5, -10), in: .positiveZ).map(\.position.z)
        )
    }
    #expect(through == 0)
    let gaps = stride(from: 1, to: across.count - 1, by: 2).map { across[$0 + 1] - across[$0] }
    #expect(gaps.count == 5 && gaps.allSatisfy { abs($0 - 10) < 0.05 }, "\(gaps)")
}

@Test func `the shelf's sides make it stiffer and can be left off`() async throws {
    let m = Mount(board: .pegboardQuarter, clearance: 0.4)
    let (with, without, box) = try await ModelFileGenerator.evaluate(environment: { _ in }) { e in
        (
            await e.measurements(of: Shelf(mount: m, depth: 60, width: 80, thickness: 4, lipHeight: 10, sides: true)).volume,
            await e.measurements(of: Shelf(mount: m, depth: 60, width: 80, thickness: 4, lipHeight: 10, sides: false)).volume,
            await e.bounds(of: Shelf(mount: m, depth: 60, width: 80, thickness: 4, lipHeight: 10, sides: false))
        )
    }
    #expect(with > without + 1000)
    #expect(abs((box?.maximum.x ?? 0) - 64) < 0.01)
    #expect(abs((box?.size.z ?? 0) - 80) < 0.01)
}

/// The smallest and largest value of every setting, as the sliders allow them, on every board and at both ends of
/// the clearance: always one solid that hangs on the board.
@Test(arguments: boards)
private func `the extremes of every setting give a working holder`(board: Board) async throws {
    for clearance in [0.1, 1.0] {
        let m = Mount(board: board, clearance: clearance)
        var cases: [(String, Hung)] = []
        for bits in 0..<64 {
            let v = (0..<6).map { (bits >> $0) & 1 }
            cases.append(("hook \(v)", hung(Hook(mount: m, reach: [15, 150][v[0]], lipHeight: [0, 40][v[1]], thickness: [4, 12][v[2]],
                                             prongs: [1, 6][v[3]], prongWidth: [6, 40][v[4]], prongSpacing: [10, 80][v[5]]))))
        }
        for bits in 0..<32 {
            let v = (0..<5).map { (bits >> $0) & 1 }
            cases.append(("tools \(v)", hung(ToolHolder(mount: m, holeDiameter: [4, 40][v[0]], holes: [1, 12][v[1]], wall: [2, 8][v[2]],
                                                    shelfThickness: [5, 30][v[3]], setback: [0, 40][v[4]]))))
            cases.append(("shelf \(v)", hung(Shelf(mount: m, depth: [20, 150][v[0]], width: [20, 200][v[1]], thickness: [3, 10][v[2]],
                                               lipHeight: [0, 40][v[3]], sides: v[4] == 1))))
        }
        for (name, holder) in cases {
            let shape = holder.geometry
            let pieces = try await ModelFileGenerator.evaluate(environment: { _ in }) { e in await e.components(of: shape).count }
            #expect(pieces == 1, "\(board), clearance \(clearance), \(name): \(pieces) pieces")
            let inside = try await overlap(holder)
            #expect(inside < 0.01, "\(board), clearance \(clearance), \(name): overlaps the board by \(inside) mm³")
        }
    }
}
