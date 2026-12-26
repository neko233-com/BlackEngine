import Foundation

guard CommandLine.arguments.count == 3 else {
    fatalError("usage: MergeAssetInfo.swift <Info.plist> <asset-info.plist>")
}

let infoURL = URL(fileURLWithPath: CommandLine.arguments[1])
let assetURL = URL(fileURLWithPath: CommandLine.arguments[2])
let readOptions: PropertyListSerialization.ReadOptions = []
guard var info = try PropertyListSerialization.propertyList(
    from: Data(contentsOf: infoURL), options: readOptions, format: nil
) as? [String: Any] else {
    fatalError("Invalid application Info.plist")
}
guard let assets = try PropertyListSerialization.propertyList(
    from: Data(contentsOf: assetURL), options: readOptions, format: nil
) as? [String: Any] else {
    fatalError("Invalid asset catalog metadata")
}

let iconKeys = assets.keys.filter { $0 == "CFBundleIcons" || $0 == "CFBundleIcons~ipad" }
guard !iconKeys.isEmpty else {
    fatalError("Asset catalog did not produce app icon metadata")
}
for key in iconKeys {
    info[key] = assets[key]
}

let merged = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
try merged.write(to: infoURL, options: .atomic)
