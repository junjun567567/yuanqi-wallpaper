"""把 iOS 单元测试里的同一份 fixture 喂给 Python 版解析器，核对期望值。

Swift 侧断言（ParserTests）写的是：
    items=2, page=2, maxPage=5, total=90
    第一条 wid=784144 name=极光雪山 resolution=3840*2160 duration=14 size=28.4
    md5=a1b2c3d4e5f60718293a4b5c6d7e8f90 encrypt_type=1(由形参 a 解出)
    第二条 scene
这个脚本用 yuanqi_core 跑同一份 HTML，确认算法层面两边一致。
"""
import sys, json, pathlib

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent          # 仓库根，yuanqi_core.py 在这里
sys.path.insert(0, str(ROOT))
import yuanqi_core as core

LIST_HTML = r'''<html><head><title>动态壁纸_元气壁纸</title></head><body>
<script>window.__NUXT__=(function(a,b,c,d){return {layout:"default",page:2,maxPage:5,total:90,
imgList:[{wid:784144,wname:"极光雪山",format:"mp4",resolution:"3840*2160",duration:14,
size:28.4,md5:"a1b2c3d4e5f60718293a4b5c6d7e8f90",md5_2k:"11223344556677889900112233445566",
video:"https://img-baofun.zhhainiao.com/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4",
preview_gif:"https://x/preview/a1b2.webp",author_name:"张三",encrypt_type:a},
{wid:784145,wname:"霓虹街道",format:"scene",md5:"ffeeddccbbaa99887766554433221100",
resolution:"2560*1440",duration:20,size:44.1,encrypt_type:1}]}}(1,"x",!0,!1));</script>
</body></html>'''

DETAIL_HTML = r'''<html><head><title>极光雪山_电脑动态壁纸_元气壁纸</title></head><body>
<script>window.__NUXT__=(function(a,b){return {videoData:{wid:784144,wname:"极光雪山",
format:"mp4",resolution:"3840*2160",duration:14,size:28.4,
md5:"a1b2c3d4e5f60718293a4b5c6d7e8f90",md5_1920:"99887766554433221100aabbccddeeff",
video:"https://img-baofun.zhhainiao.com/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4",
encrypt_type:a,author_name:"张三"}}}(1,2));</script>
</body></html>'''

fails = []

def check(label, got, want):
    ok = got == want
    print(('  OK   ' if ok else '  FAIL ') + f'{label}: got={got!r} want={want!r}')
    if not ok:
        fails.append(label)

print('== list ==')
items, info = core.parse_list(LIST_HTML)
check('items', len(items), 2)
check('page', info.get('page'), 2)
check('maxPage', info.get('maxPage'), 5)
check('total', info.get('total'), 90)

w0, w1 = items
check('wid0', w0['wid'], 784144)
check('name0', w0['wname'], '极光雪山')
check('res0', w0['resolution'], '3840*2160')
check('dur0', w0['duration'], 14)
check('size0', w0['size'], 28.4)
check('md5_0', w0['md5'], 'a1b2c3d4e5f60718293a4b5c6d7e8f90')
check('md5_2k_0', w0['md5_2k'], '11223344556677889900112233445566')
check('author0', w0['author_name'], '张三')
check('encrypt0(ref a=1)', w0.get('encrypt_type'), 1)
check('scene1', str(w1['format']).lower() == 'scene', True)

print('== detail ==')
d = core.parse_detail(DETAIL_HTML)
check('wid', d['wid'], 784144)
check('md5_1920', d['md5_1920'], '99887766554433221100aabbccddeeff')
check('encrypt(ref a=1)', d.get('encrypt_type'), 1)
check('title-strip', d.get('wname'), '极光雪山')

print('== quality chain ==')
check('fallback 4k', core.FALLBACK['4k'], ['4k', '2k', '1080'])
check('fallback 1080', core.FALLBACK['1080'], ['1080', '2k', '4k'])

print('== crypto ==')
# 造 box 链完整的假 mp4
body = b'isomisoftypdata'
import struct
fake = struct.pack('>I', 8 + len(body)) + b'ftyp' + body
check('mp4_valid(plain)', core.mp4_valid(fake), True)
check('looks_like_mp4', core.looks_like_mp4(fake), True)
cipher = core.decrypt(fake)
check('cipher != plain', cipher != fake, True)
check('roundtrip', core.decrypt(cipher), fake)
check('key len', len(core.KEY), 16)
check('key first/last', (core.KEY[0], core.KEY[-1]), (0x64, 0x68))
check('mp4_valid(garbage)', core.mp4_valid(b'\x5a' * 64), False)

print('== hash from url ==')
h = core._hash_from_url('https://cdn/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4')
check('hash_from_url', h, 'a1b2c3d4e5f60718293a4b5c6d7e8f90')
check('hash_from_url short', core._hash_from_url('https://cdn/short.mp4'), None)

print()
if fails:
    print('FAILED:', ', '.join(fails))
    sys.exit(1)
print('ALL FIXTURE EXPECTATIONS MATCH')
