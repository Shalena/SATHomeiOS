"""Import only the approved I19 package; retain source bytes and verify its manifest."""
import copy
import hashlib
import json
from pathlib import Path
import shutil
import sys
import xml.etree.ElementTree as ET

package = Path(sys.argv[1])
root = Path(__file__).resolve().parents[2]
catalog = root / "Assets.xcassets"
artifacts = root / "Sat iOS Coding iterations/Artifacts/Iteration-19"
for line in (package / "SHA256SUMS.txt").read_text().splitlines():
    digest, name = line.split(maxsplit=1)
    if hashlib.sha256((package / name).read_bytes()).hexdigest() != digest:
        raise ValueError(f"Package checksum mismatch: {name}")
shutil.copytree(package, artifacts / "Source-package", dirs_exist_ok=True)

def color(name, light, dark=None, alpha=1, dark_alpha=None):
    def entry(value, opacity, appearance=False):
        value = value.removeprefix("#")
        result = {"idiom": "universal", "color": {"color-space": "srgb", "components": {
            **{key: "0x" + value[index:index+2].upper() for key, index in [("red", 0), ("green", 2), ("blue", 4)]}, "alpha": f"{opacity:.3f}"}}}
        if appearance: result["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        return result
    entries = [entry(light, alpha)]
    if dark: entries.append(entry(dark, alpha if dark_alpha is None else dark_alpha, True))
    folder = catalog / f"{name}.colorset"
    folder.mkdir(exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({"colors": entries, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")

for name, value in [("SATBurgundy", "4F0B0B"), ("DarkBackground", "222629"), ("DarkSurface", "303538")]:
    color(name, value)
roles = {
    "Background": ("F0F2F3", "222629"), "Surface": ("FFFFFF", "303538"),
    "PrimaryText": ("1F2427", "F6F7F7"), "SecondaryText": ("454E52", "C3C9CC"),
    "Divider": ("C7CBCD", "626B70"), "SegmentedBackground": ("DDE0E2", "3B4043"),
    "SegmentedSelected": ("FFFFFF", "575F64"), "WarningSurface": ("F1E6E6", "382322"),
    "WarningTitle": ("4F0B0B", "F8E9E8"), "WarningBody": ("4D3A3A", "E5CECB"),
    "WarningDivider": ("AF7A7A", "986465"), "WarningButton": ("4F0B0B", "4F0B0B"),
    "WarningButtonBorder": ("4F0B0B", "9B6461"), "UnavailableStatus": ("677177", "ADB5BA"),
    "DisabledControl": ("E6E9EB", "424A4E"), "OperationalAccent": ("12879F", "12879F"),
    "ActiveStatus": ("12879F", "72CCD8"), "AddReadyStatus": ("086D82", "75CDD8")
}
for name, values in roles.items(): color("SAT" + name, *values)
color("SATBrandMoleculeHeader", "4F0B0B", "B58A86", .13, .19)
color("SATCardShadowPrimary", "20292D", "000000", .137, .345)
color("SATCardShadowSecondary", "20292D", "000000", .039, .133)
color("SATDeviceShadow", "161C23", "000000", .22, .5)
color("SATContactShadow", "293036", "000000", .22, .408)
color("SATControlShadow", "000000", "000000", .075, .188)

def image_set(name, source=None, filename=None, vector=False, template=False):
    folder = catalog / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    filename = filename or Path(source).name
    if source: shutil.copyfile(package / "assets" / source, folder / filename)
    props = {"template-rendering-intent": "template" if template else "original"}
    if vector: props["preserves-vector-representation"] = True
    (folder / "Contents.json").write_text(json.dumps({"images": [{"filename": filename, "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1}, "properties": props}, indent=2) + "\n")
    return folder

image_set("SATBrandMolecule", "brand-molecule-traced.svg", vector=True, template=True)
image_set("SATProductThermostat", "product_thermostat_stub.png")
image_set("SATProductWattmeter", "product_wattmeter_stub.png")
image_set("SATProductBoiler", filename="product_boiler.png")
image_set("SATFooterTexture", filename="footer_texture.png")

namespace = "http://www.w3.org/2000/svg"
ET.register_namespace("", namespace)
source = ET.parse(package / "assets/SAT_Loader_v8_Search.svg").getroot()
for identifier, name in [("sat-fixed-anchor", "SATLoaderAnchor"), ("sat-ring-geometry", "SATLoaderRing")]:
    group = next(node for node in source.iter() if node.get("id") == identifier)
    svg = ET.Element(f"{{{namespace}}}svg", {key: source.attrib[key] for key in ["width", "height", "viewBox"]})
    svg.append(copy.deepcopy(group))
    folder = image_set(name, filename=name + ".svg", vector=True, template=True)
    ET.ElementTree(svg).write(folder / (name + ".svg"), encoding="utf-8", xml_declaration=True)
print("Imported verified source package, semantic colors and static loader groups.")
