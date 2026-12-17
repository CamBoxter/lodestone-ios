"""Adds a release to source.json, the list SideStore and AltStore read to install and update.
Usage: python3 tools/source.py VERSION IPA_PATH"""
import datetime, json, os, pathlib, sys

version, ipa = sys.argv[1].lstrip("v"), pathlib.Path(sys.argv[2])
path = pathlib.Path(__file__).resolve().parent.parent / "source.json"
source = json.loads(path.read_text())
app = source["apps"][0]
repo = "https://github.com/CamBoxter/lodestone-ios"
entry = {
    "version": version,
    "buildVersion": os.environ.get("BUILD_NUMBER", "1"),
    "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "localizedDescription": os.environ.get("NOTES", f"Lodestone {version}"),
    "downloadURL": f"{repo}/releases/download/v{version}/Lodestone.ipa",
    "size": ipa.stat().st_size,
    "minOSVersion": "16.0",
}
app["versions"] = [entry] + [v for v in app["versions"] if v["version"] != version]
path.write_text(json.dumps(source, indent=2) + "\n")
print(f"source.json: added {version} ({entry['size']} bytes)")
