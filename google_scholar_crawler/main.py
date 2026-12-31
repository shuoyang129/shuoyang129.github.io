from scholarly import scholarly, ProxyGenerator
import json
from datetime import datetime
import os
import sys
import time
import traceback


MIN_PUBLICATIONS = 5
MAX_ATTEMPTS_PER_MODE = 3
BACKOFF_SECONDS = (8, 20, 40)


def _patch_free_proxy_api():
    """scholarly 1.7.11 calls get_proxy_list() with no args; free-proxy>=1.1 needs repeat."""
    try:
        from fp.fp import FreeProxy
    except Exception:
        return

    original = FreeProxy.get_proxy_list

    def compatible_get_proxy_list(self, *args, **kwargs):
        if args or "repeat" in kwargs:
            return original(self, *args, **kwargs)
        try:
            return original(self, False)
        except TypeError:
            return original(self)

    FreeProxy.get_proxy_list = compatible_get_proxy_list


def try_use_free_proxies():
    _patch_free_proxy_api()
    try:
        pg = ProxyGenerator()
        pg.FreeProxies()
        scholarly.use_proxy(pg)
        print("Using FreeProxies")
        return True
    except Exception as exc:
        print(f"FreeProxies unavailable ({exc}); trying without proxy")
        return False


def use_direct_session():
    scholarly.use_proxy(ProxyGenerator())
    print("Trying direct Google Scholar fetch")


def fetch_author(scholar_id):
    author = scholarly.search_author_id(scholar_id)
    scholarly.fill(author, sections=["basics", "indices", "counts", "publications"])
    author["updated"] = str(datetime.now())
    publications = author.get("publications") or []
    author["publications"] = {
        v["author_pub_id"]: v
        for v in publications
        if isinstance(v, dict) and v.get("author_pub_id")
    }
    return author


def validate_author(author, scholar_id):
    """Reject blocked, empty, or incomplete Scholar payloads before writing files."""
    if not isinstance(author, dict):
        raise ValueError(f"Author payload is not a mapping: {type(author).__name__}")

    returned_id = author.get("scholar_id") or author.get("container_type")
    if author.get("scholar_id") and author.get("scholar_id") != scholar_id:
        raise ValueError(
            f"Scholar ID mismatch: expected {scholar_id!r}, got {author.get('scholar_id')!r}"
        )

    name = author.get("name")
    if not isinstance(name, str) or not name.strip():
        raise ValueError("Author name missing from Scholar response")

    cited = author.get("citedby")
    if not isinstance(cited, int) or cited <= 0:
        raise ValueError(f"Invalid citedby value: {cited!r}")

    pubs = author.get("publications")
    if not isinstance(pubs, dict) or len(pubs) < MIN_PUBLICATIONS:
        count = len(pubs) if isinstance(pubs, dict) else pubs
        raise ValueError(
            f"Publications missing or incomplete: {count!r} (need at least {MIN_PUBLICATIONS})"
        )

    missing_ids = [key for key, value in pubs.items() if not key or not isinstance(value, dict)]
    if missing_ids:
        raise ValueError("One or more publication entries are malformed")

    cited_pubs = sum(
        1
        for pub in pubs.values()
        if isinstance(pub.get("num_citations"), int)
    )
    if cited_pubs == 0:
        raise ValueError("No publication citation counts were returned")

    print(
        f"Validated Scholar payload: name={name!r}, citedby={cited}, "
        f"publications={len(pubs)}, scholar_id={author.get('scholar_id') or returned_id}"
    )
    return author


def write_results(author):
    os.makedirs("results", exist_ok=True)
    data_path = "results/gs_data.json"
    badge_path = "results/gs_data_shieldsio.json"
    tmp_data = data_path + ".tmp"
    tmp_badge = badge_path + ".tmp"

    with open(tmp_data, "w", encoding="utf-8") as outfile:
        json.dump(author, outfile, ensure_ascii=False)

    shieldio_data = {
        "schemaVersion": 1,
        "label": "citations",
        "message": f"{author['citedby']}",
    }
    with open(tmp_badge, "w", encoding="utf-8") as outfile:
        json.dump(shieldio_data, outfile, ensure_ascii=False)

    os.replace(tmp_data, data_path)
    os.replace(tmp_badge, badge_path)
    print(json.dumps({"citedby": author["citedby"], "publications": len(author["publications"])}))


def crawl_once(mode, scholar_id):
    if mode == "free-proxies":
        if not try_use_free_proxies():
            raise RuntimeError("FreeProxies unavailable")
    else:
        use_direct_session()
    author = fetch_author(scholar_id)
    return validate_author(author, scholar_id)


def main():
    scholar_id = os.environ.get("GOOGLE_SCHOLAR_ID", "").strip()
    if not scholar_id:
        print("GOOGLE_SCHOLAR_ID is not set; refusing to crawl.", file=sys.stderr)
        sys.exit(1)

    modes = ["direct"]
    # Free proxies are a fallback when GitHub Actions IPs are blocked.
    modes.append("free-proxies")

    last_error = None
    diagnostics = []

    for attempt in range(1, MAX_ATTEMPTS_PER_MODE + 1):
        for mode in modes:
            label = f"{mode} attempt {attempt}/{MAX_ATTEMPTS_PER_MODE}"
            try:
                print(f"Citation crawl starting: {label}")
                author = crawl_once(mode, scholar_id)
                write_results(author)
                print(f"Citation crawl succeeded via {label}")
                return
            except Exception as exc:
                last_error = exc
                message = f"{label} failed: {type(exc).__name__}: {exc}"
                diagnostics.append(message)
                print(message)
                traceback.print_exc()

        if attempt < MAX_ATTEMPTS_PER_MODE:
            delay = BACKOFF_SECONDS[min(attempt - 1, len(BACKOFF_SECONDS) - 1)]
            print(f"Backing off {delay}s before retrying Google Scholar")
            time.sleep(delay)

    print("Google Scholar crawl failed after retries. Previous citation stats were left unchanged.")
    print("Diagnostics:")
    for item in diagnostics:
        print(f"  - {item}")
    if last_error is not None:
        print(f"Last error: {type(last_error).__name__}: {last_error}", file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    main()
