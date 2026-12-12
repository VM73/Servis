# Playwright sada appky Servis (v32 – plánované výjezdy).
# Supabase je NAHRAZENÁ falešnými daty (page.route) – ostrá DB se nečte ani nemění.
# Spuštění:  python tests\test_planovane.py      (výstup: řádky FAIL + souhrn VŠE OK / N CHYB)
import base64, functools, http.server, json, re, socketserver, sys, threading, urllib.parse
from datetime import date, timedelta
from pathlib import Path
from playwright.sync_api import sync_playwright
sys.stdout.reconfigure(encoding="utf-8", errors="replace")

KOREN = Path(__file__).resolve().parent.parent
REF = "pqehuuamgecmdmrdhmza"
UID = "11111111-1111-4111-8111-111111111111"
DNES = date.today()
d = lambda n: (DNES + timedelta(days=n)).isoformat()

# zařízení: (název, viewport, dpr, mobil, safe-area nahoře, dole)
ZARIZENI = [
    ("iPhone 14 Pro Max", (430, 932), 3, True, 59, 34),
    ("iPhone 13", (390, 844), 3, True, 47, 34),
    ("Pixel 7", (412, 915), 2.625, True, 0, 0),
    ("šířka 320", (320, 640), 2, True, 20, 0),
    ("šířka 390", (390, 760), 2, True, 0, 0),
]

def zaznam(id, datum, stav="hotovo", **k):
    z = dict(id=id, user_id=UID, skupina=None, typ="servis", uctovani=None, akce=None, datum_zasahu=datum,
             vytvoreno=f"{datum}T08:00:00+00:00", misto=None, zakaznik=None, zarizeni=None, predmet=None,
             servisni_ukony=None, technici=[], material=None, nahradni_dily=None, prace_hod=None,
             cesta_tam_hod=None, cesta_zpet_hod=None, cesta_km=None, hodiny_technici=None, prepis=None,
             audio_cesta=None, fotky=[], ke_kontrole=False, stav=stav, pozadavek=None)
    z.update(k)
    return z

def data():
    return [
        zaznam("a0000000-0000-4000-8000-000000000001", d(-20), zakaznik="Hotový Alfa", misto="Tábor",
               predmet="Výměna filtrů", technici=["Jan Novák"], prace_hod=2, cesta_km=30),
        zaznam("a0000000-0000-4000-8000-000000000002", d(-3), typ="montaz", akce="Montáž Beta",
               misto="Písek", technici=["Petr Svoboda"], prace_hod=8, cesta_km=50),
        zaznam("b0000000-0000-4000-8000-000000000001", d(0), "planovano", zakaznik="Plán Dnes s.r.o.",
               misto="České Budějovice", predmet="Servis VZT jednotky", pozadavek="P-2026-020",
               prace_hod=99, cesta_km=999),
        zaznam("b0000000-0000-4000-8000-000000000002", d(1), "planovano", typ="montaz", akce="Akce Zítra",
               misto="Strakonice", predmet="Montáž klimatizace"),
        zaznam("b0000000-0000-4000-8000-000000000003", d(10), "planovano", zakaznik="Plán Později",
               misto="Jindřichův Hradec", predmet="Revize TČ", uctovani="cn"),
    ]

def jwt():
    b = lambda o: base64.urlsafe_b64encode(json.dumps(o).encode()).decode().rstrip("=")
    return f'{b({"alg": "HS256", "typ": "JWT"})}.{b({"sub": UID, "exp": 4102444800, "role": "authenticated"})}.x'

RELACE = json.dumps({"access_token": jwt(), "refresh_token": "r", "token_type": "bearer", "expires_in": 3600,
                     "expires_at": 4102444800,
                     "user": {"id": UID, "email": "test@example.com", "aud": "authenticated", "role": "authenticated"}})

class Mock:
    def __init__(self):
        self.db = data(); self.patch = []; self.post = []; self.delete = []

    def obsluz(self, route):
        req = route.request
        u = urllib.parse.urlparse(req.url)
        tab = u.path.rsplit("/", 1)[-1]
        q = urllib.parse.parse_qs(u.query)
        js = lambda o, st=200: route.fulfill(status=st, content_type="application/json", body=json.dumps(o))
        if "/auth/v1/" in u.path:
            return js({"id": UID, "email": "test@example.com", "aud": "authenticated", "role": "authenticated"})
        if "/storage/v1/" in u.path:
            return js([])
        if tab == "profily":
            p = {"id": UID, "email": "test@example.com", "role": "technik", "aktivni": True, "aplikace": ["servis"]}
            return js(p if "object" in (req.headers.get("accept") or "") else [p])
        if tab == "technici":
            return js([{"id": 1, "jmeno": "Jan Novák", "ucet": UID, "aktivni": True},
                       {"id": 2, "jmeno": "Petr Svoboda", "ucet": None, "aktivni": True}])
        if tab == "zaznamy":
            m = req.method
            if m == "GET":
                return js(sorted(self.db, key=lambda z: (z["datum_zasahu"], z["vytvoreno"]), reverse=True))
            telo = json.loads(req.post_data or "null")
            if m == "PATCH":
                id = q["id"][0].removeprefix("eq.")
                self.patch.append((id, telo))
                for z in self.db:
                    if z["id"] == id: z.update(telo)
                return js([{"id": id}])
            if m == "POST":
                rows = telo if isinstance(telo, list) else [telo]
                self.post.extend(rows)
                for r in rows: self.db.append({**zaznam(r["id"], r.get("datum_zasahu") or d(0)), **r})
                return route.fulfill(status=201, body="")
            if m == "DELETE":
                self.delete.append(req.url); return js([])
        return js([])

# ---------- výsledky ----------
OK = 0; CHYBY = []
def over(zar, nazev, podminka, detail=""):
    global OK
    if podminka: OK += 1
    else:
        CHYBY.append(f"{zar}: {nazev} {detail}"); print(f"FAIL {zar}: {nazev} {detail}")

def server():
    class Tichy(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a): pass
    h = functools.partial(Tichy, directory=str(KOREN))
    s = socketserver.TCPServer(("127.0.0.1", 0), h)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s

def html_se_safe_area(top, bottom):
    t = (KOREN / "index.html").read_text(encoding="utf-8")
    # Chromium neumí env(safe-area-inset-*) emulovat → pevné hodnoty zařízení (Dynamic Island / home indicator)
    return t.replace("env(safe-area-inset-top)", f"{top}px").replace("env(safe-area-inset-bottom)", f"{bottom}px") \
            .replace("env(safe-area-inset-left)", "0px").replace("env(safe-area-inset-right)", "0px")

def pretece(page):
    return page.evaluate("document.documentElement.scrollWidth > document.documentElement.clientWidth + 1")

def otevri_appku(browser, base, zar, prihlasit=True):
    nazev, (w, h), dpr, mobil, top, bottom = zar
    ctx = browser.new_context(viewport={"width": w, "height": h}, device_scale_factor=dpr, is_mobile=mobil,
                              has_touch=mobil, locale="cs-CZ", service_workers="block", accept_downloads=True)
    mock = Mock()
    ctx.route(re.compile(rf"https://{REF}\.supabase\.co/.*"), mock.obsluz)
    html = html_se_safe_area(top, bottom)
    ctx.route(re.compile(r".*/index\.html(\?.*)?$"), lambda r: r.fulfill(status=200, content_type="text/html; charset=utf-8", body=html))
    if prihlasit:
        ctx.add_init_script(f"localStorage.setItem('servis-prihlaseni', {json.dumps(RELACE)});")
    page = ctx.new_page()
    chyby_js = []; page.logy = []
    page.on("pageerror", lambda e: chyby_js.append(str(e)))
    page.on("console", lambda m: page.logy.append(m.text))
    page.goto(f"{base}/index.html?debug=1")
    return ctx, page, mock, chyby_js

def box(page, sel):
    return page.locator(sel).first.bounding_box()

def test_zarizeni(browser, base, zar):
    nazev, (w, h), _, _, top, bottom = zar
    # --- bez přihlášení: přihlašovací obrazovka
    ctx, page, _, _ = otevri_appku(browser, base, zar, prihlasit=False)
    page.wait_for_selector("#prihlaseni:not(.skryto)", timeout=15000)
    over(nazev, "přihlášení: formulář vidět", page.locator("#p-email").is_visible())
    over(nazev, "přihlášení: verze 32", "verze 32" in page.locator("#prihlaseni .verze").inner_text())
    ctx.close()

    ctx, page, mock, chyby_js = otevri_appku(browser, base, zar)
    logy = page.logy
    page.wait_for_selector("#sekce-plan", timeout=15000)

    # --- oddíl Plánované
    over(nazev, "Plánované: hlavička", page.locator("#sekce-plan").inner_text().strip().upper().startswith("PLÁNOVANÉ"))
    prvni = page.evaluate("document.querySelector('#seznam .sekce-hlavicka').id")
    over(nazev, "Plánované: nahoře", prvni == "sekce-plan", prvni)
    idy = page.eval_on_selector_all(".skupina.plan .bunka", "e => e.map(x => x.dataset.id)")
    over(nazev, "Plánované: 3 v pořadí od nejbližšího", idy == [z["id"] for z in mock.db if z["stav"] == "planovano"], str(idy))
    over(nazev, "Plánované: štítek Plánováno", page.locator(".skupina.plan .stitek.plan").count() == 3)
    over(nazev, "Plánované: Dnes", page.locator(".skupina.plan .bunka-datum.dnes").count() == 1
         and "Dnes" in page.locator(".skupina.plan .bunka-datum.dnes").inner_text())
    over(nazev, "Plánované: Zítra", page.locator(".skupina.plan .bunka-datum.zitra").count() == 1)
    over(nazev, "Plánované: požadavek na kartě", "P-2026-020" in page.locator(".skupina.plan").inner_text())
    viditelne = page.evaluate("""[...document.querySelectorAll('.skupina.plan .bunka-nazev')].every(e => {
        const t = e.lastChild; const r = document.createRange(); r.selectNodeContents(t);
        const b = r.getBoundingClientRect(), n = e.getBoundingClientRect(); return b.width > 0 && b.left < n.right - 20; })""")
    over(nazev, "Plánované: název zákazníka/akce vidět vedle štítku", viditelne)
    over(nazev, "Plánované: 3× Dokončit", page.locator(".btn-dokoncit").count() == 3)
    mimo = page.eval_on_selector_all(".skupina:not(.plan) .bunka", "e => e.map(x => x.dataset.id)")
    over(nazev, "běžný seznam jen hotovo", sorted(mimo) == sorted(z["id"] for z in mock.db if z["stav"] == "hotovo"), str(mimo))
    over(nazev, "debug log počtu plánovaných", any("plánované výjezdy: 3" in l for l in logy))

    # --- souhrny bez plánovaných
    over(nazev, "souhrn počet = 2", page.locator("#s-pocet").inner_text().strip() == "2", page.locator("#s-pocet").inner_text())
    over(nazev, "souhrn km = 80", page.locator("#s-km").inner_text().strip() == "80", page.locator("#s-km").inner_text())
    over(nazev, "souhrn hodiny = 10 h", page.locator("#s-prace").inner_text().replace("\xa0", " ").strip() == "10 h",
         page.locator("#s-prace").inner_text())

    # --- rozložení (safe-area, nic pod lištou, nic přes okraj)
    over(nazev, "seznam bez vodorovného přetečení", not pretece(page))
    hl = box(page, "#sekce-plan")
    lista = page.evaluate("""(() => { const s = document.querySelector('#sekce-plan');
        const els = [...document.querySelectorAll('body *')].filter(e => { const c = getComputedStyle(e);
          return (c.position === 'sticky' || c.position === 'fixed') && e.offsetHeight > 0 && e.getBoundingClientRect().top <= 0 + 1 && !e.closest('.sheet') && !e.closest('.skryto'); });
        return els.length ? Math.max(...els.map(e => e.getBoundingClientRect().bottom)) : 0; })()""")
    over(nazev, f"lišta respektuje safe-area {top}px", lista >= top, f"spodek lišty {lista}")
    over(nazev, "Plánované nezajíždí pod horní lištu", hl and hl["y"] >= lista - 0.5, f"{hl} lišta {lista}")
    tl = page.locator(".btn-dokoncit").first
    tl.scroll_into_view_if_needed()
    page.evaluate("document.querySelector('.btn-dokoncit').scrollIntoView({block:'center'})")
    b = tl.bounding_box()
    over(nazev, "Dokončit ≥ 44 px vysoké", b and b["height"] >= 44, str(b))
    over(nazev, "Dokončit celé ve viewportu", b and b["y"] >= top and b["y"] + b["height"] <= h - bottom and b["x"] >= 0 and b["x"] + b["width"] <= w, str(b))
    nahore = page.evaluate("(() => { const b = document.querySelector('.btn-dokoncit').getBoundingClientRect();"
                           " const e = document.elementFromPoint(b.x + b.width / 2, b.y + b.height / 2); return !!e && !!e.closest('.btn-dokoncit'); })()")
    over(nazev, "Dokončit není ničím zakryté", nahore)

    # --- hledání: plánované se štítkem
    page.fill("#hledat", "Plán Dnes")
    page.wait_for_timeout(200)
    over(nazev, "hledání: plánovaný nalezen se štítkem", page.locator(".skupina.plan .stitek.plan").count() == 1)
    over(nazev, "hledání: hotové skryté", page.locator(".skupina:not(.plan) .bunka").count() == 0)
    page.fill("#hledat", "Hotový Alfa")
    page.wait_for_timeout(200)
    over(nazev, "hledání: hotový bez oddílu Plánované", page.locator("#sekce-plan").count() == 0
         and page.locator(".skupina .bunka").count() == 1)
    page.fill("#hledat", "")
    page.wait_for_timeout(200)

    # --- filtr typu platí i pro plánované
    page.click("#seg-typ button[data-v='montaz']")
    page.wait_for_timeout(200)
    over(nazev, "filtr Montáž: 1 plánovaná", page.locator(".skupina.plan .bunka").count() == 1)
    page.click("#seg-typ button[data-v='vse']")
    page.wait_for_timeout(200)

    # --- exporty bez plánovaných
    csv = page.evaluate("vytvorCsv(vyberProExport())")
    txt = page.evaluate("vytvorText(vyberProExport())")
    over(nazev, "export CSV bez plánovaných", "Plán" not in csv and "Akce Zítra" not in csv and "Hotový Alfa" in csv and "Montáž Beta" in csv)
    over(nazev, "export text bez plánovaných", "Plán" not in txt and "Akce Zítra" not in txt and "Hotový Alfa" in txt)
    over(nazev, "export text souhrn 2 záznamy", "2 záznamy" in txt, txt.splitlines()[1] if len(txt.splitlines()) > 1 else txt)
    page.click("#btn-export")
    over(nazev, "okno exportu: 2 záznamy", "2 záznamy" in page.locator("#export-titul").inner_text())
    with page.expect_download() as dl:
        page.click("#exp-soubor")
    obsah = Path(dl.value.path()).read_text(encoding="utf-8-sig")
    over(nazev, "stažené CSV bez plánovaných", "Plán" not in obsah and "Hotový Alfa" in obsah)

    # --- Dokončit → zrušit nic nemění
    page.evaluate("window.scrollTo(0,0)")
    page.locator(".btn-dokoncit").nth(2).click()
    page.wait_for_selector("#sheet.otevreno")
    page.wait_for_timeout(400)
    over(nazev, "Dokončit: titulek", page.locator("#sheet-titul").inner_text() == "Dokončit výjezd")
    over(nazev, "Dokončit: tlačítko Dokončit", page.locator("#btn-ulozit").inner_text() == "Dokončit")
    over(nazev, "Dokončit: budoucí datum zachováno", page.input_value("#f-datum") == d(10), page.input_value("#f-datum"))
    over(nazev, "Dokončit: předvyplněný zákazník", page.input_value("#f-zakaznik") == "Plán Později")
    over(nazev, "Dokončit: přihlášený technik", [x.replace("✓", "").strip() for x in page.locator(".technici-vyber button.on").all_inner_texts()] in (["Novák"], ["Jan Novák"]),
         str(page.locator(".technici-vyber button.on").all_inner_texts()))
    # rozložení formuláře
    over(nazev, "formulář bez vodorovného přetečení", not page.evaluate(
        "(() => { const s = document.querySelector('#sheet-obsah') || document.querySelector('.sheet'); return s.scrollWidth > s.clientWidth + 1; })()"))
    nb = box(page, "#btn-ulozit"); tb = box(page, "#sheet-titul")
    over(nazev, f"formulář: lišta pod safe-area {top}px", nb and nb["y"] >= top and tb["y"] >= top, f"{nb} {tb}")
    over(nazev, "formulář: Dokončit/Zrušit ve viewportu", nb and nb["x"] + nb["width"] <= w and box(page, "#btn-zrusit")["x"] >= 0)
    page.evaluate("(() => { const s = document.querySelector('#sheet-obsah'); s.scrollTop = s.scrollHeight; })()")
    page.wait_for_timeout(300)
    sm = box(page, "#btn-smazat")
    over(nazev, f"formulář: konec nad spodním okrajem ({bottom}px)", sm and sm["y"] + sm["height"] <= h - bottom, str(sm))
    fd = page.locator("#f-datum"); fd.scroll_into_view_if_needed()
    page.evaluate("document.querySelector('#f-datum').scrollIntoView({block:'start'})")
    page.wait_for_timeout(200)
    db = fd.bounding_box(); lb = page.evaluate("document.querySelector('#sheet-titul').closest('header,nav,div').getBoundingClientRect().bottom")
    over(nazev, "formulář: pole pod lištou se neschová (scroll)", db and db["y"] >= lb - 0.5, f"{db} lišta {lb}")
    page.click("#btn-zrusit")
    page.wait_for_timeout(300)
    over(nazev, "Zrušit: žádný zápis", not mock.patch and not mock.post)

    # --- Dokončit → uložit = UPDATE téhož řádku na hotovo
    page.locator(".btn-dokoncit").nth(2).click()
    page.wait_for_selector("#sheet.otevreno")
    page.wait_for_timeout(300)
    # P3 se účtuje dle CN → hodiny se nezadávají, technik doplní předmět
    page.fill("#f-predmet", "Revize TČ – hotovo")
    page.click("#btn-ulozit")
    page.wait_for_timeout(800)
    pid = "b0000000-0000-4000-8000-000000000003"
    over(nazev, "Dokončit: 1× PATCH téhož řádku", len(mock.patch) == 1 and mock.patch[0][0] == pid, str(mock.patch)[:200])
    t = mock.patch[0][1] if mock.patch else {}
    over(nazev, "Dokončit: stav hotovo", t.get("stav") == "hotovo")
    over(nazev, "Dokončit: datum beze změny", t.get("datum_zasahu") == d(10))
    over(nazev, "Dokončit: technik + předmět", t.get("technici") == ["Jan Novák"] and t.get("predmet") == "Revize TČ – hotovo", str(t)[:200])
    over(nazev, "Dokončit: žádný nový řádek", not mock.post)
    over(nazev, "Dokončit: debug log id", any("Dokončit" in l and pid in l for l in logy))
    page.wait_for_selector("#sheet:not(.otevreno)")
    page.wait_for_timeout(600)
    over(nazev, "po Dokončit: 2 plánované", page.locator(".skupina.plan .bunka").count() == 2)
    over(nazev, "po Dokončit: souhrn 3", page.locator("#s-pocet").inner_text().strip() == "3")

    # --- běžná úprava plánovaného zůstane planovano
    mock.patch.clear()
    page.locator(".skupina.plan .bunka").first.click()
    page.wait_for_selector("#sheet.otevreno")
    page.wait_for_timeout(300)
    over(nazev, "úprava plánovaného: Uložit (ne Dokončit)", page.locator("#btn-ulozit").inner_text() == "Uložit")
    page.fill("#f-predmet", "Servis VZT jednotky – upraveno")
    page.click("#btn-ulozit")
    page.wait_for_timeout(800)
    t = mock.patch[0][1] if mock.patch else {}
    over(nazev, "úprava plánovaného: stav planovano", t.get("stav") == "planovano", str(t)[:120])
    page.wait_for_timeout(500)
    over(nazev, "úprava plánovaného: stále v Plánovaných", page.locator(".skupina.plan .bunka").count() == 2)

    # --- hotový záznam: bez Dokončit, úprava stav neposílá
    mock.patch.clear()
    page.locator(".skupina:not(.plan) .bunka").first.click()
    page.wait_for_selector("#sheet.otevreno")
    page.wait_for_timeout(300)
    over(nazev, "hotový: tlačítko Uložit", page.locator("#btn-ulozit").inner_text() == "Uložit")
    page.click("#btn-ulozit")
    page.wait_for_timeout(800)
    t = mock.patch[0][1] if mock.patch else {}
    over(nazev, "hotový: úprava bez pole stav", mock.patch and "stav" not in t, str(t)[:120])
    page.wait_for_timeout(400)

    # --- nový záznam: stav neposílá (výchozí hotovo z DB)
    page.click("#btn-novy")
    page.wait_for_selector("#sheet.otevreno")
    page.wait_for_timeout(300)
    over(nazev, "nový: titulek Nový záznam", page.locator("#sheet-titul").inner_text() == "Nový záznam")
    page.fill("#f-zakaznik", "Nový Zákazník")
    page.click("#btn-ulozit")
    page.wait_for_timeout(800)
    over(nazev, "nový: 1 INSERT bez stav", len(mock.post) == 1 and "stav" not in mock.post[0], str(mock.post)[:150])
    over(nazev, "bez chyb JS", not chyby_js, str(chyby_js)[:200])
    ctx.close()

def main():
    srv = server()
    base = f"http://127.0.0.1:{srv.server_address[1]}"
    with sync_playwright() as p:
        browser = p.chromium.launch()
        for zar in ZARIZENI:
            try:
                test_zarizeni(browser, base, zar)
            except Exception as e:
                CHYBY.append(f"{zar[0]}: výjimka {e!r}"[:300]); print(f"FAIL {zar[0]}: výjimka {e!r}"[:300])
        browser.close()
    srv.shutdown()
    print(f"{OK} OK, {len(CHYBY)} FAIL")
    print("VŠE OK" if not CHYBY else f"{len(CHYBY)} CHYB")
    sys.exit(1 if CHYBY else 0)

if __name__ == "__main__":
    main()
