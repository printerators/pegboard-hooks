import Cadova
import Pegboard

// Every model is one holder shape, and the page lists them in this order. To add a shape, write it on top of Mount
// (see Holders.swift) and add a model for it here, stood up to print: the page picks it up, with its settings, by itself.
await Project(options: .format3D(.stl)) {
    Metadata(
        title: "Pegboard hooks",
        description: "Hooks, tool holders and shelves for IKEA Skådis and pegboard.",
        license: "MIT"
    )

    // Shared by every shape
    @Parameter("Board", description: "Which board it hangs on")
    var board = Board.skadis

    @Parameter("Clearance", in: 0.1...1, step: 0.05, unit: "mm", description: "Room between the tabs and the holes. Print the fit test to find yours: lower is snugger.")
    var clearance = 0.4

    await Model("hook") {
        Metadata(title: "Hook", description: "One or more hooks side by side, for tools, cables, bags and headphones.")
        @Parameter("Reach", in: 15...150, step: 1, unit: "mm", description: "How far the hook reaches out from the board")
        var reach = 40.0
        @Parameter("Tip height", in: 0...40, step: 1, unit: "mm", description: "How far the tip rises, so things don't slide off")
        var lipHeight = 12.0
        @Parameter("Thickness", in: 4...12, step: 0.5, unit: "mm", description: "Thickness of the hook. Thicker holds more weight.")
        var thickness = 6.0
        @Parameter("Hooks", in: 1...6, description: "How many hooks side by side")
        var prongs = 1
        @Parameter("Hook width", in: 6...40, step: 1, unit: "mm")
        var prongWidth = 12.0
        @Parameter("Hook spacing", in: 10...80, step: 1, unit: "mm", description: "From one hook to the next, centre to centre")
        var prongSpacing = 30.0

        Hook(mount: Mount(board: board, clearance: clearance), reach: reach, lipHeight: lipHeight, thickness: thickness,
             prongs: prongs, prongWidth: prongWidth, prongSpacing: prongSpacing)
            .standingUp()
    }

    await Model("tool-holder") {
        Metadata(title: "Tool holder", description: "A row of holes for screwdrivers, pliers, brushes or pens.")
        @Parameter("Hole diameter", in: 4...40, step: 0.5, unit: "mm", description: "A little more than the tool's shaft")
        var holeDiameter = 10.0
        @Parameter("Holes", in: 1...12)
        var holes = 5
        @Parameter("Wall", in: 2...8, step: 0.5, unit: "mm", description: "Material around and between the holes")
        var wall = 3.0
        @Parameter("Shelf thickness", in: 5...30, step: 1, unit: "mm", description: "How deep the holes are")
        var shelfThickness = 10.0
        @Parameter("Setback", in: 0...40, step: 1, unit: "mm", description: "Room between the board and the holes, for wide handles")
        var setback = 6.0

        ToolHolder(mount: Mount(board: board, clearance: clearance), holeDiameter: holeDiameter, holes: holes, wall: wall,
                   shelfThickness: shelfThickness, setback: setback)
            .standingUp()
    }

    await Model("shelf") {
        Metadata(title: "Shelf", description: "A small shelf with a lip, for spray cans, glue and boxes.")
        @Parameter("Depth", in: 20...150, step: 1, unit: "mm")
        var depth = 60.0
        @Parameter("Width", in: 20...200, step: 1, unit: "mm")
        var width = 80.0
        @Parameter("Thickness", in: 3...10, step: 0.5, unit: "mm")
        var thickness = 4.0
        @Parameter("Lip height", in: 0...40, step: 1, unit: "mm", description: "A rim at the front, so things don't slide off")
        var lipHeight = 10.0
        @Parameter("Sides", description: "Sloping sides at both ends, which make the shelf much stiffer")
        var sides = true

        Shelf(mount: Mount(board: board, clearance: clearance), depth: depth, width: width, thickness: thickness,
              lipHeight: lipHeight, sides: sides)
            .standingUp()
    }

    await Model("fit-test") {
        Metadata(title: "Fit test", description: "Only the part that hangs on the board: a quick print to check the fit before a large holder.")
        FitTest(mount: Mount(board: board, clearance: clearance))
            .standingUp()
    }
}
