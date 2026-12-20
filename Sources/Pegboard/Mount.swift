import Cadova

/// The part every holder hangs by: a plate against the front of the board, a tab through a hole in every column of
/// holes the plate covers, locking behind the board, and a straight peg one hole below each that keeps the holder from
/// tipping forward. The tabs are centred on the plate. A new holder shape only has to put its item on the plate's front
/// face, from ``front`` outwards, between ``bottom`` and ``top``.
///
/// Holders are drawn as they hang: x points away from the board, whose front face is at x = 0; y points up; z runs
/// along the board, from 0 to the holder's width. They print standing up the same way, so the shelf or the hook's arm
/// lies on the bed: ``standingUp()`` turns a drawn holder into that, with z up as slicers expect.
///
/// - Skådis: the tab is an L. Its bar goes through the slot and its leg hangs down behind the board. It goes in at the
///   top of the slot and drops until the bar rests on the bottom, and the leg then sits behind solid board. Seen from
///   the front, the tab's ends are rounded like the slot's, so it passes through the full height of the slot. Standing
///   up, the bar and the leg overhang the plate's back, so they print on a little support.
/// - Pegboard: the top peg is the hook of a proven printable pegboard holder: a round rod, snug in the hole, straight
///   through the board, whose underside then curves up into a short tip behind the board. The tip's front face rises at
///   45°, so it prints standing up without support. You tilt the holder up, put the hook in and swing it down. The
///   parts that go through the board follow its thickness; the bend and the tip follow the rod's size.
public struct Mount: Sendable {
    public var board: Board
    /// Room between a tab and the hole it goes through, in total
    public var clearance: Double

    public init(board: Board, clearance: Double) {
        self.board = board
        self.clearance = clearance
    }

    public static let plateThickness = 4.0
    /// Plate beyond the tabs, above the top one and below the anti-tip peg
    static let margin = 3.0

    // Skådis tab: bar height and leg length. Together they stay under the slot height less the largest clearance.
    static let barHeight = 6.0
    static let legLength = 8.0
    /// Printed standing up, the leg's layers run across it, so it is made thick. There is room behind the board for it.
    static let legThickness = 4.5
    /// Height of the Skådis anti-tip peg. It has to be short enough to drop with the tab: see ``lift``.
    static let pegHeight = 7.0

    /// The x of the plate's front face, where a holder's item starts
    public var front: Double { Self.plateThickness }

    /// Width of the tabs, along z
    public var tabWidth: Double {
        board == .skadis ? Board.skadisSlotWidth - clearance : board.holeDiameter - clearance
    }

    /// For Skådis: how high the bar's flat underside rests above the lowest point of the slot. The slot's round end
    /// meets the bar's corners before its middle.
    public var barRest: Double {
        let r = Board.skadisSlotWidth / 2, half = tabWidth / 2
        return r - (r * r - half * half).squareRoot()
    }

    // Pegboard hook, measured from the reference holder: for a 5.95 rod, the underside bends up with a radius of 6.4,
    // the tip's back is 5.55 behind where the bend starts, and its top is 6.98 above the rod's centre.
    /// Pegboard: the rod's radius. It rests on the bottom of its hole.
    var rodRadius: Double { tabWidth / 2 }
    /// Pegboard: radius of the curve under the hook
    public var bendRadius: Double { rodRadius * 6.4 / 2.975 }
    /// Pegboard: from the board's front to the back of the hook's tip
    public var hookDepth: Double { board.thickness + rodRadius * 5.55 / 2.975 }
    /// Pegboard: the top of the hook's tip, above the rod's centre
    public var hookHeight: Double { rodRadius * 6.98 / 2.975 }
    /// Pegboard: where the tip's 45° front face leaves the top of the rod, just behind the board
    public var hookFace: Double { board.thickness + 0.35 }

    /// For Skådis: how far the holder is lifted to put it in or take it out, from where it hangs. In the slot the
    /// whole tab must fit, so the lift is at least what lets the leg clear the slot's bottom.
    public var lift: Double { Self.legLength - barRest + clearance / 2 }

    /// Top of the plate. The top tab's bar underside, or the top rod's centre, is at y = 0.
    public var top: Double {
        board == .skadis ? Self.barHeight + Self.margin : tabWidth / 2 + Self.margin
    }

    /// Bottom of the plate, below the anti-tip peg
    public var bottom: Double {
        board == .skadis
            ? -barRest - board.pitch - Self.margin
            : -board.pitch - tabWidth / 2 - Self.margin
    }

    /// From one column of holes to the next. Skådis staggers alternate columns by half a pitch, so the next column at
    /// the same height is a whole pitch away.
    public var columnSpacing: Double { board.pitch }

    /// Where the tabs go along z on a plate `width` wide: in every column of holes the plate covers, centred on it
    public func columns(width: Double) -> [Double] {
        let width = max(width, tabWidth)
        let count = Int(((width - tabWidth) / columnSpacing + 1e-9).rounded(.down)) + 1
        let first = width / 2 - Double(count - 1) * columnSpacing / 2
        return (0..<count).map { first + Double($0) * columnSpacing }
    }

    /// The plate, `width` along z, with the tabs behind it
    public func plate(width: Double) -> any Geometry3D {
        MountGeometry(mount: self, width: max(width, tabWidth))
    }
}

struct MountGeometry: Geometry3D {
    var mount: Mount
    var width: Double

    var body: any Geometry3D {
        let board = mount.board
        let gap = board.thickness + mount.clearance   // from the board's front to behind it, with room to spare
        let plate = Box(x: Mount.plateThickness, y: mount.top - mount.bottom, z: width)
            .translated(y: mount.bottom)

        let columns = mount.columns(width: width)
        if board == .skadis {
            let w = mount.tabWidth, a = Mount.barHeight, leg = Mount.legLength, legT = Mount.legThickness
            let back = -(gap + legT)
            let pegBottom = -mount.barRest - board.pitch
            plate.adding {
                for centre in columns {
                    // The L: bar through the slot, leg down behind the board, rounded like the slot seen from the front
                    Box(x: -back + 0.5, y: a, z: w).translated(x: back)
                        .adding { Box(x: legT, y: a + leg, z: w).translated(x: back, y: -leg) }
                        .intersecting { stadiumRod(width: w, bottom: -leg, top: a, from: back - 1, to: 1) }
                        .translated(z: centre - w / 2)
                    // The anti-tip peg in the slot below, resting on its bottom
                    stadiumRod(width: w, bottom: pegBottom, top: pegBottom + Mount.pegHeight, from: -board.thickness, to: 0.5)
                        .translated(z: centre - w / 2)
                }
            }
        } else {
            let d = mount.tabWidth, r = mount.rodRadius, t = board.thickness
            let bend = mount.bendRadius, depth = mount.hookDepth, height = mount.hookHeight, face = mount.hookFace
            // The hook's side profile, drawn with u running back from the board's front, then turned to x = -u.
            // Underside: straight through the board, then a curve up to the back of the tip.
            let reach = depth - t, end = asin(min(reach / bend, 1))
            let curve = (0...12).map { k -> Vector2D in
                let a = end * Double(k) / 12
                return [t + bend * sin(a), -r + bend - bend * cos(a)]
            }
            let outline: [Vector2D] = [[-Mount.plateThickness, -r], [t, -r]] + curve
                + [[depth, height], [face + height - r, height], [face, r], [-Mount.plateThickness, r]]
            let hook = Polygon(outline.map { [-$0.x, $0.y] })
                .rounded(insideRadius: 1.5, outsideRadius: 0.5)
                // Round across, so the rod is round where it goes through the hole
                .extruded(height: d, topEdge: .fillet(radius: r * 0.999), bottomEdge: .fillet(radius: r * 0.999))
            plate.adding {
                for z in columns {
                    hook.translated(z: z - d / 2)
                    // The anti-tip peg in the hole below, with its end chamfered
                    Circle(diameter: d).extruded(height: t + 0.5, topEdge: .chamfer(depth: 0.6))
                        .rotated(y: -90°).translated(x: 0.5, y: -board.pitch, z: z)
                }
            }
        }
    }
}

/// A rod along x from `from` to `to`, whose cross-section is `width` along z (from z = 0) and runs from `bottom` to
/// `top` along y, with round ends: the shape of a Skådis slot.
func stadiumRod(width: Double, bottom: Double, top: Double, from x0: Double, to x1: Double) -> any Geometry3D {
    let r = width / 2, height = top - bottom
    // Drawn with x as the rod's z and y as its y, extruded along z, then turned so that the extrusion runs along -x
    return Rectangle(x: width, y: max(height - width, 0.001))
        .translated(y: r)
        .adding {
            Circle(diameter: width).translated(x: r, y: r)
            Circle(diameter: width).translated(x: r, y: height - r)
        }
        .translated(y: bottom)
        .extruded(height: x1 - x0)
        .rotated(y: -90°)
        .translated(x: x1)
}

public extension Geometry3D {
    /// Stands a holder up for printing: from the coordinates it is drawn in, with y up, to z up, as slicers expect.
    /// Along the board it then runs from y = 0 to y = -width.
    func standingUp() -> any Geometry3D {
        rotated(x: 90°)
    }
}
