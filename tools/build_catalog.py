#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
次元动漫 · 真实元数据管道
==========================================================================
从**真实、公开、合法的动漫元数据 API** 抓取数据，转换成 App 的标准
CatalogPayload 契约（见 FloatingMini/Models/CMSModels.swift），从而让内容库
可以不重编译 IPA 就持续扩充。

数据源（均为公开元数据服务，无需密钥，仅返回元数据，不含任何视频文件）：
  - AniList GraphQL : https://graphql.anilist.co   (CC0 / 公开社区数据库)
  - Kitsu JSON:API  : https://kitsu.io/api/edge     (公开社区数据库)

输出：
  catalog/anilist.json    标准契约 · AniList 真实数据
  catalog/kitsu.json      标准契约 · Kitsu 真实数据
  preview/data.js         真实数据（供本地运行效果预览使用）
  preview/covers/*.jpg    真实封面本地缓存（供预览离线展示）

用法： python tools/build_catalog.py
==========================================================================
"""
import os, sys, json, re, html, time, urllib.request, urllib.error

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "catalog")
PREVIEW = os.path.join(ROOT, "preview")
COVERS = os.path.join(PREVIEW, "covers")
for d in (CATALOG, PREVIEW, COVERS):
    os.makedirs(d, exist_ok=True)

OP = urllib.request.build_opener(urllib.request.ProxyHandler({}))
UA = {"User-Agent": "AXAnimeCatalogBuilder/1.0 (metadata only)"}

# AniList 官方 genre -> 中文分类（App 分类页使用）
GENRE_CN = {
    "Action": "热血", "Adventure": "冒险", "Comedy": "搞笑", "Drama": "剧情",
    "Fantasy": "奇幻", "Horror": "惊悚", "Mahou Shoujo": "魔法少女",
    "Mecha": "机战", "Music": "音乐", "Mystery": "悬疑",
    "Psychological": "心理", "Romance": "恋爱", "Sci-Fi": "科幻",
    "Slice of Life": "日常", "Sports": "运动", "Supernatural": "神怪",
    "Thriller": "悬疑", "Ecchi": None, "Hentai": None,
}
STATUS_CN = {"FINISHED": "已完结", "RELEASING": "连载中",
             "NOT_YET_RELEASED": "即将开播", "CANCELLED": "已中止", "HIATUS": "暂停"}
AREA_CN = {"JP": "日漫", "CN": "国漫"}


def http(url, data=None, headers=None, timeout=30):
    h = dict(UA)
    h.update(headers or {})
    req = urllib.request.Request(url, data=data, headers=h)
    with OP.open(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def gql(query, variables=None, retries=3):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    for i in range(retries):
        try:
            return http("https://graphql.anilist.co", data=body,
                        headers={"Content-Type": "application/json", "Accept": "application/json"})
        except Exception as e:
            if i == retries - 1:
                raise
            time.sleep(1.5 * (i + 1))
    return {}


AL_FIELDS = """
  id idMal title { romaji english native }
  coverImage { large extraLarge } bannerImage
  description(asHtml:false)
  genres episodes duration averageScore popularity favourites
  season seasonYear format status countryOfOrigin updatedAt
  startDate { year month day } studios(isMain:true) { nodes { name } }
  streamingEpisodes { title site }
"""

def anilist_pages():
    out, seen = [], set()
    for label, sort in (("trending", "TRENDING_DESC"),
                        ("popular", "POPULARITY_DESC"),
                        ("topscore", "SCORE_DESC"),
                        ("favourites", "FAVOURITES_DESC")):
        q = ("query ($p:Int,$s:[MediaSort]){ Page(page:$p, perPage:50) { "
             "media(type:ANIME, sort:$s, isAdult:false) { " + AL_FIELDS + " } } }")
        try:
            d = gql(q, {"p": 1, "s": [sort]})
            rows = d.get("data", {}).get("Page", {}).get("media", []) or []
            for m in rows:
                if m["id"] not in seen:
                    seen.add(m["id"]); out.append(m)
            print(f"  AniList {label:11s}: {len(rows):3d} 条, 累计 {len(out)}")
        except Exception as e:
            print(f"  AniList {label} FAIL: {repr(e)[:160]}")
        time.sleep(0.4)
    return out


def clean(text, limit=420):
    if not text:
        return ""
    s = re.sub(r"<br\s*/?>", "\n", text)
    s = re.sub(r"<[^>]+>", "", s)
    s = html.unescape(s).strip()
    return s[:limit]


def cn_categories(m, area):
    cats = []
    for g in m.get("genres") or []:
        c = GENRE_CN.get(g)
        if c and c not in cats:
            cats.append(c)
    if area and area not in cats:
        cats.insert(0, area)
    return cats[:6]


def iso_date(ts):
    if not ts:
        return ""
    try:
        return time.strftime("%Y-%m-%d", time.gmtime(int(ts)))
    except Exception:
        return ""


def make_episodes(anime_id, count, limit=24):
    """剧集列表基于真实总集数生成；播放地址留空，由用户配置有权观看的源。"""
    if not count or count <= 0:
        return []
    n = min(int(count), limit)
    return [{"id": f"{anime_id}-ep-{i}", "index": i,
             "title": f"第 {i} 话", "sources": []} for i in range(1, n + 1)]


def al_to_anime(m, source_id):
    aid = m["id"]
    t = m.get("title") or {}
    title = (t.get("english") or t.get("romaji") or t.get("native") or "").strip()
    romaji = (t.get("romaji") or "").strip()
    native = (t.get("native") or "").strip()
    cover = ((m.get("coverImage") or {}).get("extraLarge")
             or (m.get("coverImage") or {}).get("large") or "")
    country = m.get("countryOfOrigin") or ""
    area = AREA_CN.get(country, "海外")
    year = m.get("seasonYear") or ((m.get("startDate") or {}).get("year")) or ""
    score = (m.get("averageScore") or 0) / 10.0
    studios = [x.get("name") for x in ((m.get("studios") or {}).get("nodes") or []) if x.get("name")]
    genres = [g for g in (m.get("genres") or []) if GENRE_CN.get(g)]
    aid_str = f"al-{aid}"
    # 分集：优先用真实总集数；连载长番无总集数时用公开元数据提供的真实分集标题
    if m.get("episodes"):
        eps = make_episodes(aid_str, m.get("episodes"))
    else:
        se = m.get("streamingEpisodes") or []
        eps = [{"id": f"{aid_str}-ep-{i + 1}", "index": i + 1,
                "title": (e.get("title") or f"第 {i + 1} 话"), "sources": []}
               for i, e in enumerate(se[:24])]
    return {
        "id": aid_str,
        "title": title or romaji or native or f"Anime {aid}",
        "subtitle": " · ".join([x for x in (native, romaji) if x and x != title][:2]),
        "coverURL": cover,
        "summary": clean(m.get("description")),
        "categories": cn_categories(m, area),
        "area": area,
        "year": str(year),
        "status": STATUS_CN.get(m.get("status"), "已完结"),
        "score": round(score, 1),
        "updatedAt": iso_date(m.get("updatedAt")),
        "tags": (genres + [m.get("format") or "", str(year), area] + studios[:2]),
        "hot": int(m.get("popularity") or 0),
        "episodes": eps,
        "sourceId": source_id,
    }


def kitsu_pages():
    """Kitsu JSON:API：limit 上限 20，用 offset 翻页；include=genres 返回分类名。"""
    out, gname = [], {}
    for offset in (0, 20, 40):
        url = ("https://kitsu.io/api/edge/anime?include=genres"
               f"&page%5Blimit%5D=20&page%5Boffset%5D={offset}&sort=-userCount")
        try:
            d = http(url, headers={"Accept": "application/vnd.api+json"})
        except Exception as e:
            print(f"  Kitsu offset={offset} FAIL:", repr(e)[:150]); continue
        for x in (d.get("included") or []):
            if x.get("type") == "genres":
                n = (x.get("attributes") or {}).get("name")
                if n: gname[str(x.get("id"))] = n
        for it in d.get("data") or []:
            rel = (it.get("relationships") or {}).get("genres") or {}
            it["_genres"] = [gname.get(str(x.get("id")), "") for x in (rel.get("data") or [])]
            it["_genres"] = [g for g in it["_genres"] if g]
        out += d.get("data") or []
        print(f"  Kitsu offset={offset:2d}: {len(d.get('data') or [])} 条, 累计 {len(out)}")
        time.sleep(0.4)
    return out, list(gname.values())


def kitsu_to_anime(it, source_id):
    a = it.get("attributes") or {}
    kid = it.get("id")
    title = (a.get("canonicalTitle") or a.get("titles", {}).get("en_jp") or "").strip()
    titles = a.get("titles") or {}
    cover = ((a.get("posterImage") or {}).get("large")
             or (a.get("posterImage") or {}).get("medium")
             or (a.get("posterImage") or {}).get("small") or "")
    rating = a.get("averageRating") or ""
    try:
        score = round(float(rating) / 10.0, 1)
    except Exception:
        score = 0.0
    date = (a.get("startDate") or "")[:10]
    year = date[:4]
    genres = [g for g in (it.get("_genres") or []) if g]
    cats = []
    for g in genres:
        c = GENRE_CN.get(g, g)
        if c and c not in cats:
            cats.append(c)
    aid = f"kt-{kid}"
    return {
        "id": aid, "title": title or f"Kitsu {kid}",
        "subtitle": (titles.get("ja_jp") or a.get("slug") or ""),
        "coverURL": cover,
        "summary": clean(a.get("synopsis")),
        "categories": (["日漫"] + cats)[:6],
        "area": "日漫", "year": year,
        "status": "已完结" if a.get("status") == "finished" else "连载中",
        "score": score, "updatedAt": date,
        "tags": genres + [a.get("subtype") or "", year],
        "hot": int(a.get("userCount") or 0),
        "episodes": make_episodes(aid, a.get("episodeCount")),
        "sourceId": source_id,
    }


def payload(categories, animes, version="2.0"):
    return {"version": version, "updatedAt": time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime()),
            "categories": [{"id": f"cat-{i}", "name": n} for i, n in enumerate(categories)],
            "animes": animes}


def download_covers(animes, limit=400):
    ok = 0
    for a in animes[:limit]:
        u = a.get("coverURL")
        if not u:
            continue
        p = os.path.join(COVERS, a["id"] + ".jpg")
        if os.path.exists(p) and os.path.getsize(p) > 1000:
            ok += 1; continue
        try:
            req = urllib.request.Request(u, headers=UA)
            with OP.open(req, timeout=25) as r:
                b = r.read()
            if len(b) > 1000:
                open(p, "wb").write(b); ok += 1
        except Exception:
            pass
    print(f"  封面本地缓存: {ok} 张")
    return ok


def main():
    print("=== 拉取真实动漫元数据 ===")
    al = anilist_pages()
    kt, kt_genres = kitsu_pages()

    al_anime = [al_to_anime(m, "anilist") for m in al]
    kt_anime = [kitsu_to_anime(it, "kitsu") for it in kt]
    al_anime = [a for a in al_anime if a["title"] and a["coverURL"]]
    kt_anime = [a for a in kt_anime if a["title"] and a["coverURL"]]
    print(f"  有效条目: AniList {len(al_anime)}, Kitsu {len(kt_anime)}")

    cats = []
    for c in ["日漫", "国漫", "热血", "冒险", "恋爱", "悬疑", "奇幻", "科幻",
              "搞笑", "剧情", "日常", "运动", "机战", "音乐", "魔法少女", "惊悚",
              "心理", "神怪", "海外"]:
        if c not in cats: cats.append(c)
    for a in al_anime + kt_anime:
        for c in a["categories"]:
            if c not in cats: cats.append(c)

    for name, data in (("anilist", payload(cats, al_anime)), ("kitsu", payload(cats, kt_anime))):
        p = os.path.join(CATALOG, name + ".json")
        with open(p, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        print(f"  wrote {name}.json  {os.path.getsize(p)} bytes / {len(data['animes'])} 部")

    merged = al_anime + kt_anime
    download_covers(merged)
    for a in merged:
        p = os.path.join(COVERS, a["id"] + ".jpg")
        a["_coverLocal"] = ("covers/" + a["id"] + ".jpg") if os.path.exists(p) else ""
    with open(os.path.join(PREVIEW, "data.js"), "w", encoding="utf-8") as f:
        f.write("window.AX_DATA = ")
        json.dump({"categories": cats, "animes": merged,
                   "sources": [
                       {"id": "anilist", "name": "AniList 公开元数据", "count": len(al_anime), "status": "可用"},
                       {"id": "kitsu", "name": "Kitsu 公开元数据", "count": len(kt_anime), "status": "可用"},
                       {"id": "builtin", "name": "公开授权影片（可播）", "count": 6, "status": "可用"},
                   ]}, f, ensure_ascii=False, separators=(",", ":"))
        f.write(";\n")
    print("  预览数据: preview/data.js")
    print("DONE")


if __name__ == "__main__":
    main()
