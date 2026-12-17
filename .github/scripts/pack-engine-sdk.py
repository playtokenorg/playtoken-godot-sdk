from argparse import ArgumentParser
from pathlib import Path
import re
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


VERSION_SOURCES = {
    "godot": Path("addons/playtoken/playtoken.gd"),
    "roblox": Path("src/Capture.luau"),
}


def model_item(class_name, name, value_type, property_name, value, referent):
    item = ElementTree.Element("Item", {"class": class_name, "referent": referent})
    fields = ElementTree.SubElement(item, "Properties")
    ElementTree.SubElement(fields, "string", {"name": "Name"}).text = name
    ElementTree.SubElement(fields, value_type, {"name": property_name}).text = value
    return item


def pack_godot(package, artifact, license_file):
    addon = package / "addons/playtoken"
    files = [path.relative_to(package) for path in addon.rglob("*") if path.suffix in {".gd", ".cfg"}]
    files.append(Path("README.md"))
    if license_file.is_file():
        files.append(Path("LICENSE.md"))
    with ZipFile(artifact, "w", compression=ZIP_DEFLATED) as archive:
        for path in sorted(files):
            entry = ZipInfo(path.as_posix(), (2026, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, (package / path).read_bytes(), ZIP_DEFLATED, 9)


def script_item(package, class_name, name, path, referent, disabled=False):
    source = (package / path).read_text(encoding="utf-8") if path else "return {}\n"
    item = model_item(class_name, name, "ProtectedString", "Source", source, referent)
    if disabled:
        ElementTree.SubElement(item.find("Properties"), "bool", {"name": "Disabled"}).text = "true"
    return item


def roblox_sdk(package, license_file):
    sdk = script_item(package, "ModuleScript", "PlayToken", "src/init.luau", "RBX0")
    sdk.append(script_item(package, "ModuleScript", "Capture", VERSION_SOURCES["roblox"], "RBX1"))
    if license_file.is_file():
        license_text = license_file.read_text(encoding="utf-8")
        sdk.append(model_item("StringValue", "License", "string", "Value", license_text, "RBX2"))
    return sdk


def write_model(item, artifact):
    model = ElementTree.Element("roblox", {"version": "4"})
    model.append(item)
    ElementTree.ElementTree(model).write(artifact, encoding="utf-8", xml_declaration=False)


def pack_roblox(package, artifact, license_file):
    write_model(roblox_sdk(package, license_file), artifact)


def pack_roblox_plugin(package, artifact, license_file):
    plugin = script_item(package, "Script", "PlayTokenConnect", "plugin/PlayTokenConnect.server.luau", "RBX10")
    plugin.append(script_item(package, "ModuleScript", "Connect", "plugin/Connect.luau", "RBX11"))
    plugin.append(script_item(package, "ModuleScript", "Install", "plugin/Install.luau", "RBX12"))
    plugin.append(script_item(package, "Script", "PlayTokenAutoStart", "plugin/AutoStart.server.luau", "RBX13", True))
    plugin.append(script_item(package, "ModuleScript", "PlayTokenConfig", None, "RBX14"))
    plugin.append(roblox_sdk(package, license_file))
    write_model(plugin, artifact)


def main():
    parser = ArgumentParser()
    parser.add_argument("engine", nargs="?", choices=VERSION_SOURCES)
    parser.add_argument("--package", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--tag")
    args = parser.parse_args()
    if not args.engine and not args.package:
        parser.error("choose an engine or specify a standalone SDK with --package")

    package = args.package or Path("packages") / f"sdk-{args.engine}"
    engines = [engine for engine, source in VERSION_SOURCES.items() if (package / source).is_file()]
    if len(engines) != 1 or (args.engine and args.engine != engines[0]):
        parser.error("package must contain exactly one matching engine SDK")
    engine = engines[0]
    license_file = package / "LICENSE.md"
    suffix = ""
    if args.tag:
        runtime = (package / VERSION_SOURCES[engine]).read_text(encoding="utf-8")
        version = re.search(r'^(?:const|local) VERSION (?::=|=) "([^"]+)"$', runtime, re.MULTILINE)
        if not version or args.tag != f"v{version[1]}" or not re.fullmatch(
            r"v[0-9]+\.[0-9]+\.[0-9]+", args.tag
        ):
            parser.error("tag must be a version that matches the SDK runtime")
        if not license_file.is_file():
            parser.error("a public release needs LICENSE.md")
        suffix = f"-{version[1]}"

    output = args.output or package / "dist"
    output.mkdir(parents=True, exist_ok=True)
    if engine == "godot":
        artifact = output / f"playtoken-godot{suffix}.zip"
        pack_godot(package, artifact, license_file)
    else:
        artifact = output / f"PlayToken{suffix}.rbxmx"
        pack_roblox(package, artifact, license_file)
        plugin = output / f"PlayTokenPlugin{suffix}.rbxmx"
        pack_roblox_plugin(package, plugin, license_file)
        print(artifact)
        artifact = plugin
    print(artifact)


if __name__ == "__main__":
    main()
