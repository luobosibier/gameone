"""Run python server/package.py to build portable source archives, without local settings."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
out = root / "dist"
out.mkdir(exist_ok=True)


def add_tree(zip_file, folder):
    for path in sorted((root / folder).rglob("*")):
        if path.is_file() and path.suffix not in {".import", ".pyc"} and not path.name.startswith("."):
            zip_file.write(path, path.relative_to(root).as_posix())


with ZipFile(out / "Thermidor-Server.zip", "w", ZIP_DEFLATED) as z:
    add_tree(z, "core")
    for name in ("server/main.gd", "server/room.gd", "server/start.ps1", "server/README.md", "tests/online_test.gd"):
        z.write(root / name, name)
    z.writestr("project.godot", 'config_version=5\n\n[application]\nconfig/name="ThermidorServer"\n')

with ZipFile(out / "Thermidor-Client.zip", "w", ZIP_DEFLATED) as z:
    for folder in ("assets", "core", "net", "scenes"):
        add_tree(z, folder)
    for name in ("project.godot", "CREDITS.md", "README.md", "server/README.md", "热月前夜-规则说明书-v3.0.md"):
        z.write(root / name, name)

for path in sorted(out.glob("Thermidor-*.zip")):
    with ZipFile(path) as z:
        assert z.testzip() is None
    print(path.name, path.stat().st_size)
