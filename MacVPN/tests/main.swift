import Foundation

// Exercise the production configuration builder without installing routes or a TUN.
let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let data = try Data(contentsOf: source.appendingPathComponent("tun-template.json"))
let manual = DirectSite(host: "manual.example", addresses: ["93.184.216.34"])
let duplicate = DirectSite(host: "test.ru", addresses: ["93.184.216.35"])
for mode in ["automatic", "mixed", "manual", "only"] {
    var config = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let split = try SplitTunnel(
        sites: mode == "mixed" ? [manual, duplicate] : (mode == "manual" ? [manual] : []),
        directRuSites: mode == "automatic" || mode == "mixed",
        vpnSites: mode == "only" ? ["test.ru"] : []
    )
    try split.configure(&config, uid: getuid(), serviceDirectory: source)
    try JSONSerialization.data(withJSONObject: config).write(to: URL(fileURLWithPath: mode + ".json"))
}
