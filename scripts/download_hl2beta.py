#!/usr/bin/env python3
"""从 hl2-beta.ru 下载 Portal_2_3916_Jul_28_2009.7z。

站点带有 JS Cookie 反爬（首次请求返回设置 bpc Cookie 的脚本页），
本脚本自动完成 Cookie 握手，然后以多线程分片（Range）方式下载并写入目标文件。
支持断点续传：已完成的 2MB 分片编号记录在 <out>.state 中，重新运行会自动跳过。
"""
import os
import re
import socket
import sys
import time
import threading
import queue
import urllib3.util.connection as _urllib3_conn
import requests

# GitHub Actions 运行器不支持 IPv6：hl2-beta.ru 同时有 AAAA 记录，
# urllib3 会尝试 IPv6 导致 "Network is unreachable"，这里强制只用 IPv4。
_urllib3_conn.allowed_gai_family = lambda: socket.AF_INET

UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)
SRC = "https://hl2-beta.ru/index.php?action=downloads;sa=downfile&id=355"
FINAL = "https://hl2-beta.ru/downloads/portal/Portal_2_3916_Jul_28_2009.7z"
TOTAL = 2467743900  # 服务器返回的 Content-Length
CHUNK = 2 * 1024 * 1024
WORKERS = int(os.environ.get("HL2_WORKERS", "16"))
MAX_RETRY = 10

lock = threading.Lock()
session_holder = {"s": None, "t": 0.0}


def new_session():
    s = requests.Session()
    s.headers["User-Agent"] = UA
    ad = requests.adapters.HTTPAdapter(pool_connections=WORKERS + 8, pool_maxsize=WORKERS + 8)
    s.mount("https://", ad)
    s.mount("http://", ad)
    r = s.get(SRC, timeout=30)
    m = re.search(r"bpc=([0-9a-f]+)", r.text)
    if m:
        s.cookies.set("bpc", m.group(1), domain="hl2-beta.ru", path="/")
        # 再请求一次拿到 302 跳转并换取会话 Cookie（PHPSESSID 等）
        s.get(SRC, allow_redirects=False, timeout=30)
    return s


def get_session(force=False):
    with lock:
        s = session_holder["s"]
        if force or s is None or time.time() - session_holder["t"] > 600:
            s = new_session()
            session_holder["s"] = s
            session_holder["t"] = time.time()
        return s


def fetch_chunk(idx):
    start = idx * CHUNK
    end = min(start + CHUNK, TOTAL) - 1
    hdr = {"Range": f"bytes={start}-{end}", "Referer": SRC}
    last_err = None
    for attempt in range(MAX_RETRY):
        try:
            s = get_session(force=(attempt > 0 and attempt % 3 == 0))
            r = s.get(FINAL, headers=hdr, timeout=(15, 120))
            if r.status_code == 206 and len(r.content) == end - start + 1:
                return r.content
            if r.status_code == 200 and len(r.content) == 215:
                # 反爬挑战页：刷新会话
                get_session(force=True)
            last_err = f"HTTP {r.status_code}, len={len(r.content)}"
        except Exception as e:  # noqa: BLE001
            last_err = repr(e)
        time.sleep(min(2 ** attempt, 15))
    raise RuntimeError(f"chunk {idx} 失败: {last_err}")


fd = None


def worker(q, state_path, progress):
    while True:
        try:
            idx = q.get_nowait()
        except queue.Empty:
            return
        try:
            data = fetch_chunk(idx)
            os.pwrite(fd, data, idx * CHUNK)
            with lock:
                progress["bytes"] += len(data)
                with open(state_path, "a") as f:
                    f.write(f"{idx}\n")
        except Exception as e:  # noqa: BLE001
            with lock:
                progress["failed"].append(idx)
            print(f"[ERR] {e}", flush=True)
        finally:
            q.task_done()


def main():
    global fd
    out = sys.argv[1]
    if len(sys.argv) > 1 and os.path.dirname(out):
        os.makedirs(os.path.dirname(out), exist_ok=True)
    n_chunks = (TOTAL + CHUNK - 1) // CHUNK
    state_path = out + ".state"

    if os.path.exists(out) and os.path.getsize(out) == TOTAL and os.path.exists(state_path):
        with open(state_path) as f:
            done_n = len({x for x in f if x.strip().isdigit()})
        if done_n >= n_chunks:
            print(f"已存在完整文件（{TOTAL} 字节），跳过下载: {out}", flush=True)
            return

    done_set = set()
    if os.path.exists(state_path):
        with open(state_path) as f:
            done_set = {int(x) for x in f if x.strip().isdigit()}
    done_set = {i for i in done_set if i < n_chunks}

    fd = os.open(out, os.O_RDWR | os.O_CREAT, 0o644)
    os.ftruncate(fd, TOTAL)

    q = queue.Queue()
    for i in range(n_chunks):
        if i not in done_set:
            q.put(i)
    todo = q.qsize()
    print(
        f"总计 {TOTAL/1e9:.2f} GB, {n_chunks} 片, 已完成 {len(done_set)} 片, 待下载 {todo} 片, 并发 {WORKERS}",
        flush=True,
    )
    if todo == 0:
        print("全部完成", flush=True)
        return

    for attempt in range(MAX_RETRY):
        try:
            get_session()
            break
        except Exception as e:  # noqa: BLE001
            print(f"初始化会话失败 (第 {attempt + 1} 次): {e!r}", flush=True)
            time.sleep(min(2 ** attempt, 15))
    else:
        print("无法建立下载会话，退出", flush=True)
        sys.exit(4)
    progress = {"bytes": len(done_set) * CHUNK, "failed": []}
    t0 = time.time()
    start_bytes = progress["bytes"]
    threads = [
        threading.Thread(target=worker, args=(q, state_path, progress), daemon=True)
        for _ in range(WORKERS)
    ]
    for t in threads:
        t.start()

    while any(t.is_alive() for t in threads):
        time.sleep(20)
        dt = max(time.time() - t0, 1)
        sp = (progress["bytes"] - start_bytes) / 1024 / dt
        eta = (TOTAL - progress["bytes"]) / 1024 / sp if sp > 0 else 0
        print(
            f"进度 {progress['bytes']/TOTAL*100:.2f}%  "
            f"{progress['bytes']/1e9:.2f}/{TOTAL/1e9:.2f} GB  "
            f"速度 {sp:.0f} KB/s  剩余约 {eta/60:.1f} 分钟",
            flush=True,
        )

    for t in threads:
        t.join()

    if progress["failed"]:
        print("失败分片:", progress["failed"], flush=True)
        sys.exit(2)

    size = os.path.getsize(out)
    with open(out, "rb") as f:
        magic = f.read(6)
    if size != TOTAL or magic != b"7z\xbc\xaf'\x1c":
        print(f"文件校验失败: size={size}, magic={magic!r}", flush=True)
        sys.exit(3)
    print(f"下载完成并通过基础校验: {out} ({size} 字节)", flush=True)


if __name__ == "__main__":
    main()