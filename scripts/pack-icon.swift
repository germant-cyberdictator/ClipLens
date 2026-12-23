// Pack the existing PNG representations without decoding or resizing them.
import Foundation
func chunk(_ kind: String, _ bytes: Data) -> Data {
    var length = UInt32(bytes.count + 8).bigEndian
    return Data(kind.utf8) + Data(bytes: &length, count: 4) + bytes
}
var entries = Data()
for (type, size, retina) in [
    ("icp4",16,false), ("ic11",16,true), ("icp5",32,false), ("ic12",32,true),
    ("ic07",128,false), ("ic13",128,true), ("ic08",256,false), ("ic14",256,true),
    ("ic09",512,false), ("ic10",512,true)
] {
    let scale = retina ? "@2x" : ""
    let file = "ClipLens.iconset/icon_\(size)x\(size)\(scale).png"
    entries.append(chunk(type, try Data(contentsOf: URL(fileURLWithPath: file))))
}
try chunk("icns", entries).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
