import Cadova

/// The boards a holder can hang on. The raw values are what the page and saved settings use.
///
/// IKEA publishes no drawing of Skådis; its numbers are the ones the community has measured and everyone designing
/// accessories uses: upright slots 5 wide and 15 tall with round ends, 40 apart in a row and in a column (alternate rows
/// are staggered by 20), in a board 5 thick. Pegboard has round holes on a 1 inch grid: 1/4 inch holes in 1/4 inch
/// board, or 3/16 inch holes in 1/8 inch board.
public enum Board: String, ParameterChoice, Sendable {
    case skadis
    case pegboardQuarter
    case pegboardEighth

    public var displayName: String {
        switch self {
        case .skadis: "IKEA Skådis"
        case .pegboardQuarter: "Pegboard 1/4\""
        case .pegboardEighth: "Pegboard 1/8\""
        }
    }

    /// From one hole to the next one below it, where the anti-tip peg goes
    public var pitch: Double { self == .skadis ? 40 : 25.4 }

    /// Thickness of the board
    public var thickness: Double {
        switch self {
        case .skadis: 5
        case .pegboardQuarter: 6.35
        case .pegboardEighth: 3.175
        }
    }

    /// Diameter of a round pegboard hole. Skådis has slots instead.
    public var holeDiameter: Double {
        switch self {
        case .skadis: 0
        case .pegboardQuarter: 6.35
        case .pegboardEighth: 4.7625
        }
    }

    public static let skadisSlotWidth = 5.0
    public static let skadisSlotHeight = 15.0
}
