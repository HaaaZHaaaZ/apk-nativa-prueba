#!/usr/bin/env python3
"""Publica la Release de una versión con los artefactos de SU compilación, comprobando cada archivo.

    GITHUB_TOKEN=... python3 tools/publicar.py <commit>            # espera al CI y publica
    GITHUB_TOKEN=... python3 tools/publicar.py <commit> --simular  # comprueba todo sin publicar

Descarga siempre en una carpeta temporal nueva, así no se puede subir un archivo de otra versión.
Sube en orden: APK, juego.zip y, el último, update.json (con él los móviles ven la versión nueva).
"""
import hashlib
import io
import json
import os
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

REPO = "HaaaZHaaaZ/apk-nativa-prueba"
API = f"https://api.github.com/repos/{REPO}"
APK = "cerdito-jugueton-apk-infantil.apk"
TOKEN = os.environ.get("GITHUB_TOKEN", "").strip()


class SinAuth(urllib.request.HTTPRedirectHandler):
    """Al redirigir a otro servidor (descargas) no se envía el token."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        n = super().redirect_request(req, fp, code, msg, headers, newurl)
        if n:
            n.remove_header("Authorization")
        return n


WEB = urllib.request.build_opener(SinAuth)


def pide(url, data=None, tipo=None, metodo=None):
    h = {"Accept": "application/vnd.github+json", "User-Agent": "publicar"}
    if TOKEN:
        h["Authorization"] = f"Bearer {TOKEN}"
    if tipo:
        h["Content-Type"] = tipo
    try:
        with WEB.open(urllib.request.Request(url, data=data, headers=h, method=metodo), timeout=300) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"ERROR {e.code} en {url.split('?')[0]}: {e.read()[:300].decode(errors='replace')}")


def js(url, **k):
    return json.loads(pide(url, **k))


def sha(b):
    return hashlib.sha256(b).hexdigest()


def main():
    simular = "--simular" in sys.argv
    commit = next((a for a in sys.argv[1:] if not a.startswith("-")), "")
    if len(commit) < 7:
        sys.exit(__doc__)
    if not TOKEN:
        sys.exit("ERROR: falta GITHUB_TOKEN")
    for _ in range(60):
        runs = [r for r in js(f"{API}/actions/runs?branch=godot-3d&per_page=20")["workflow_runs"] if r["head_sha"].startswith(commit) and r["name"] == "Godot Android"]
        if runs and runs[0]["status"] == "completed":
            break
        time.sleep(15)
    else:
        sys.exit("ERROR: el CI de ese commit no ha terminado")
    run = runs[0]
    if run["conclusion"] != "success":
        sys.exit(f"ERROR: CI {run['id']} terminó en {run['conclusion']}: no se publica")
    arts = {a["name"]: a for a in js(f"{API}/actions/runs/{run['id']}/artifacts")["artifacts"]}
    f = {}
    with tempfile.TemporaryDirectory() as d:
        for pre, nombres in (("cerdito-jugueton-3d-", [APK]), ("actualizacion-", ["juego.zip", "update.json"])):
            a = next((v for k, v in arts.items() if k == pre + run["head_sha"]), None)
            if not a:
                sys.exit(f"ERROR: falta el artefacto {pre}{run['head_sha'][:7]} (¿firma temporal?)")
            z = zipfile.ZipFile(io.BytesIO(pide(a["archive_download_url"])))
            for n in nombres:
                z.extract(n, d)
                f[n] = open(os.path.join(d, n), "rb").read()
    info = json.loads(json.loads(f["update.json"])["payload"])
    tag = f"godot-v{info['version']}"
    # comprobaciones: nada de archivos de otra versión
    if sha(f["juego.zip"]) != info["sha256"] or len(f["juego.zip"]) != info["size"]:
        sys.exit("ERROR: juego.zip no corresponde a update.json")
    if info["url"] != f"https://github.com/{REPO}/releases/download/{tag}/juego.zip":
        sys.exit("ERROR: la dirección firmada no coincide con el tag")
    viejos = {a.get("digest"): r["tag_name"] for r in js(f"{API}/releases?per_page=30") for a in r["assets"] if r["tag_name"] != tag}
    for n in (APK, "juego.zip"):
        if f"sha256:{sha(f[n])}" in viejos:
            sys.exit(f"ERROR: {n} es el mismo de {viejos['sha256:' + sha(f[n])]}")
    if f"assets/project.binary" not in zipfile.ZipFile(io.BytesIO(f[APK])).namelist():
        sys.exit("ERROR: el APK no contiene el juego")
    print(f"CI {run['id']} · {tag} · build {info['build']}")
    for n, b in f.items():
        print(f"  {n}: {len(b)} bytes  {sha(b)}")
    if simular:
        print("Simulación correcta: no se ha publicado nada")
        return
    if any(r["tag_name"] == tag for r in js(f"{API}/releases?per_page=30")):
        sys.exit(f"ERROR: la Release {tag} ya existe")
    # borrador -> subir -> comprobar -> publicar: nadie ve una versión a medias
    rel = js(f"{API}/releases", data=json.dumps({"tag_name": tag, "target_commitish": run["head_sha"], "name": f"Cerdito Juguetón {info['version']}", "draft": True,
             "body": "Si ya tienes la 2.3.0 o posterior, se actualiza sola al volver a abrirla. Si no, instala el APK."}).encode(), tipo="application/json")
    for n in (APK, "juego.zip", "update.json"):
        a = js(f"https://uploads.github.com/repos/{REPO}/releases/{rel['id']}/assets?name={n}", data=f[n], tipo="application/octet-stream")
        if a["size"] != len(f[n]) or a.get("digest") not in (None, f"sha256:{sha(f[n])}"):
            sys.exit(f"ERROR: {n} se subió mal; la Release {rel['id']} queda en borrador")
        print("  subido", n)
    js(f"{API}/releases/{rel['id']}", data=json.dumps({"draft": False, "make_latest": "true"}).encode(), tipo="application/json", metodo="PATCH")
    time.sleep(5)
    pub = json.loads(json.loads(pide(f"https://github.com/{REPO}/releases/latest/download/update.json"))["payload"])
    print("PUBLICADA" if pub["build"] == info["build"] else "ERROR: latest no apunta a esta versión", f"https://github.com/{REPO}/releases/tag/{tag}")


main()
