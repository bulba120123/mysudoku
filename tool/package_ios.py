"""Package the latest Flutter device release for SideStore and AirDrop."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import plistlib

root = Path(__file__).resolve().parents[1] / 'build/ios'
app = root / 'iphoneos/Runner.app'
out = root / 'ipa'
out.mkdir(exist_ok=True)
info = plistlib.loads((app / 'Info.plist').read_bytes())
kst = timezone(timedelta(hours=9))
built = datetime.fromtimestamp((app / 'Frameworks/App.framework/App').stat().st_mtime, kst)
stem = f"sudoku-{built:%Y%m%d-%H%M%S}-b{info['CFBundleVersion']}"
ipa = out / (stem + '.ipa')
transfer = out / (stem + '-AirDrop.zip')
with ZipFile(ipa, 'w', ZIP_DEFLATED) as archive:
    for item in sorted(app.rglob('*')):
        if item.is_file() and not item.name.startswith('._'):
            archive.write(item, 'Payload/Runner.app/' + item.relative_to(app).as_posix())
with ZipFile(ipa) as archive:
    archive.getinfo('Payload/Runner.app/' + info['CFBundleExecutable'])
    assert archive.testzip() is None
with ZipFile(transfer, 'w') as archive:
    archive.write(ipa, ipa.name)
with ZipFile(transfer) as archive:
    assert archive.read(ipa.name) == ipa.read_bytes()
print(ipa, transfer, sep='\n')
