"""Build resources from the project's bundled artwork, never the user's library."""
from pathlib import Path
import json, re
from PIL import Image
root=Path(__file__).resolve().parent.parent
out=root/'.build/win'
out.mkdir(parents=True,exist_ok=True)
icon=root/'.build/Icon.png'
if not icon.is_file():
    icon=root/'Resources/AppIcon.icns'
Image.open(icon).convert('RGBA').save(out/'MiaoCursor.ico', sizes=[(d,d) for d in (16,24,32,40,48,64,128,256)])
with open(out/'coats.h','w',encoding='utf-8') as h:
    h.write('#pragma once\n#include "cat.h"\ninline const Coat builtins[] = {\n')
    for p in [*sorted((root/'Resources/Cats').glob('*.json')),root/'Resources/Example.txt']:
        c=json.loads(p.read_text())
        assert c['pattern'] in ['solid','tabby','calico','tuxedo']
        values=[c[q] for q in ('coat','shadow','mark','eyes','nose','ear','background')]
        assert all(re.fullmatch('[0-9A-Fa-f]{6}',v) for v in values)
        h.write('    {L%s,L%s,Pattern::%s,%s},\n'%(json.dumps(c['name'],ensure_ascii=False),json.dumps(c['breed'],ensure_ascii=False),c['pattern'],','.join('0x'+v for v in values)))
    h.write('};\n')
