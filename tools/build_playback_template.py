# -*- coding: utf-8 -*-
"""
生成「播放源订阅契约」模板 playback.template.json。

用途：把 catalog/*.json 里的真实番剧与真实剧集 id 抽出来，生成 App 可导入的
playback.json 骨架。sources 数组刻意留空 —— 视频地址必须由你填入「自己有权使用」
的 m3u8 / MP4，我们不内置、也不冒充任何动漫正片。

填好地址后：
  1. 放到任意静态托管 / 自有服务端，作为「授权订阅 JSON 源」填进 App 的播放源管理；
  2. 或直接复制内容到「播放源管理 → 导入 playback.json」，即可真实播放。

契约格式：
{
  "version": "1.0",
  "updatedAt": "...",
  "providerId": "my-authorized-source",
  "note": "...",
  "items": [
    { "animeId": "al-21", "episodeId": "al-21-e1",
      "sources": [
        {"id":"...", "name":"主线路", "url":"https://.../1.m3u8", "type":"hls", "quality":"高清"},
        {"id":"...", "name":"备用线路", "url":"https://.../1.mp4", "type":"mp4", "quality":"标清"}
      ]}
  ]
}
"""
import json
import os
import sys
import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "catalog")
OUT_DIR = os.path.join(ROOT, "playback")
OUT = os.path.join(OUT_DIR, "playback.template.json")

MAX_ANIME = int(sys.argv[1]) if len(sys.argv) > 1 else 20


def load_catalog():
    animes = []
    for name in ("anilist.json", "kitsu.json"):
        p = os.path.join(CATALOG, name)
        if not os.path.exists(p):
            continue
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        animes.extend(d.get("animes", []))
    return animes


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    animes = load_catalog()
    items = []
    for a in animes[:MAX_ANIME]:
        for e in a.get("episodes", []):
            items.append({
                "animeId": a["id"],
                "episodeId": e["id"],
                "sources": [],   # 由你填写有权使用的地址；可填多条备用线路
            })
    feed = {
        "version": "1.0",
        "updatedAt": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
        "providerId": "my-authorized-source",
        "note": "播放源订阅契约模板：animeId/episodeId 来自真实元数据 API，sources 需填入你有权使用的 m3u8/MP4 地址（可多条备用线路）。本模板不含任何视频地址，也不含盗版或 VIP 解析内容。",
        "items": items,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(feed, f, ensure_ascii=False, indent=2)
    print("catalog animes:", len(animes))
    print("template items (real episode ids):", len(items))
    print("written:", OUT, os.path.getsize(OUT), "bytes")
    print("样例: ", json.dumps(items[0], ensure_ascii=False) if items else "无")


if __name__ == "__main__":
    main()
