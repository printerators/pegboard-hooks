import Cadova

// The holders. Each one is the mount's plate plus an item on its front face, drawn as a side profile (x out from the
// board, y up) and extruded along z, as it hangs. The plate's own outline is part of each profile, so rounding the
// profile also rounds the inside corner where the item meets the plate, which is where a holder takes its load.
// Each item sits at the bottom of the plate, so once the holder is stood up to print, it lies on the bed.

/// What every holder shape offers, so the tests can hang any of them on a board
public protocol Holder: Geometry3D {
    var mount: Mount { get }
    /// Width along the board
    var width: Double { get }
}

/// The outline of the plate, for adding to an item's profile before rounding
private func plateProfile(_ mount: Mount) -> any Geometry2D {
    Rectangle(x: Mount.plateThickness, y: mount.top - mount.bottom).translated(y: mount.bottom)
}

/// One or more J-shaped hooks side by side
public struct Hook: Holder {
    public var mount: Mount
    /// How far each hook reaches out from the plate
    public var reach: Double
    /// How far the tip rises above the hook's arm
    public var lipHeight: Double
    /// Thickness of the arm and the tip
    public var thickness: Double
    public var prongs: Int
    /// Width of each hook, along the board
    public var prongWidth: Double
    /// From one hook to the next, centre to centre
    public var prongSpacing: Double

    public init(mount: Mount, reach: Double, lipHeight: Double, thickness: Double, prongs: Int, prongWidth: Double, prongSpacing: Double) {
        self.mount = mount
        self.reach = reach
        self.lipHeight = lipHeight
        self.thickness = thickness
        self.prongs = prongs
        self.prongWidth = prongWidth
        self.prongSpacing = prongSpacing
    }

    public var width: Double { prongWidth + Double(max(prongs, 1) - 1) * prongSpacing }

    public var body: any Geometry3D {
        let x0 = mount.front, y0 = mount.bottom, t = thickness
        mount.plate(width: width)
            .adding {
                for i in 0..<max(prongs, 1) {
                    plateProfile(mount)
                        .adding {
                            Rectangle(x: reach, y: t).translated(x: x0, y: y0)
                            Rectangle(x: t, y: t + lipHeight).translated(x: x0 + reach - t, y: y0)
                        }
                        .rounded(insideRadius: 3, outsideRadius: t * 0.4)
                        .extruded(height: prongWidth)
                        .translated(z: Double(i) * prongSpacing)
                }
            }
    }
}

/// A shelf with a row of holes, for screwdrivers, pliers, brushes and pens
public struct ToolHolder: Holder {
    public var mount: Mount
    public var holeDiameter: Double
    public var holes: Int
    /// Material around and between the holes
    public var wall: Double
    /// Thickness of the shelf, which is how deep the holes are
    public var shelfThickness: Double
    /// Room between the plate and the holes, for handles that are wider than their shafts
    public var setback: Double

    public init(mount: Mount, holeDiameter: Double, holes: Int, wall: Double, shelfThickness: Double, setback: Double) {
        self.mount = mount
        self.holeDiameter = holeDiameter
        self.holes = holes
        self.wall = wall
        self.shelfThickness = shelfThickness
        self.setback = setback
    }

    public var width: Double { Double(max(holes, 1)) * (holeDiameter + wall) + wall }
    public var depth: Double { setback + holeDiameter + 2 * wall }
    /// Where the holes' centres are, along x
    public var holeX: Double { mount.front + setback + wall + holeDiameter / 2 }
    /// Where hole `i`'s centre is, along z
    public func holeZ(_ i: Int) -> Double { wall + holeDiameter / 2 + Double(i) * (holeDiameter + wall) }

    public var body: any Geometry3D {
        let y0 = mount.bottom
        mount.plate(width: width)
            .adding {
                plateProfile(mount)
                    .adding { Rectangle(x: depth, y: shelfThickness).translated(x: mount.front, y: y0) }
                    .rounded(insideRadius: 3, outsideRadius: 1.5)
                    .extruded(height: width)
            }
            .subtracting {
                // Upright through the shelf, which is also how they print
                for i in 0..<max(holes, 1) {
                    Cylinder(diameter: holeDiameter, height: shelfThickness + 2)
                        .rotated(x: -90°)
                        .translated(x: holeX, y: y0 - 1, z: holeZ(i))
                }
            }
    }
}

/// A shelf with a lip at the front, and optionally a sloping side at each end
public struct Shelf: Holder {
    public var mount: Mount
    public var depth: Double
    public var width: Double
    public var thickness: Double
    public var lipHeight: Double
    public var sides: Bool

    public init(mount: Mount, depth: Double, width: Double, thickness: Double, lipHeight: Double, sides: Bool) {
        self.mount = mount
        self.depth = depth
        self.width = width
        self.thickness = thickness
        self.lipHeight = lipHeight
        self.sides = sides
    }

    public var body: any Geometry3D {
        let x0 = mount.front, y0 = mount.bottom, t = thickness
        mount.plate(width: width)
            .adding {
                plateProfile(mount)
                    .adding {
                        Rectangle(x: depth, y: t).translated(x: x0, y: y0)
                        Rectangle(x: t, y: t + lipHeight).translated(x: x0 + depth - t, y: y0)
                    }
                    .rounded(insideRadius: 3, outsideRadius: t * 0.4)
                    .extruded(height: width)
                if sides {
                    // From the top of the plate down to the top of the lip, at both ends
                    for z in [0, width - t] {
                        Polygon([[x0 - 0.5, y0 + t - 0.5], [x0 - 0.5, mount.top], [x0 + depth, y0 + t + lipHeight], [x0 + depth, y0 + t - 0.5]])
                            .extruded(height: t)
                            .translated(z: z)
                    }
                }
            }
    }
}

/// Only the mount, with one tab, as a quick print to try the fit on your board before printing a large holder
public struct FitTest: Holder {
    public var mount: Mount

    public init(mount: Mount) {
        self.mount = mount
    }

    public static let width = 12.0
    public var width: Double { Self.width }

    public var body: any Geometry3D {
        mount.plate(width: Self.width)
    }
}
