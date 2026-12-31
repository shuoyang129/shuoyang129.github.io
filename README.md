# Shuo Yang — Academic Homepage

Personal academic homepage of **Shuo Yang (杨硕)**, Associate Professor at Shenzhen MSU-BIT University.

- Site: [https://shuoyang129.github.io/](https://shuoyang129.github.io/)
- Chinese: [https://shuoyang129.github.io/zh/](https://shuoyang129.github.io/zh/)
- Repository: [shuoyang129/shuoyang129.github.io](https://github.com/shuoyang129/shuoyang129.github.io)
- [中文说明](./docs/README-zh.md)

Research interests on this site are Computer Vision, Vision & Language, and Embodied AI.

## Contents

- `_pages/about.md` and `_pages/about-zh.md`: English and Chinese homepage content
- `_data/publications.yml`: publication list used by both languages
- `_config.yml`: site title, description, author profile, and analytics
- `google_scholar_crawler/`: GitHub Action that refreshes citation counts on the `google-scholar-stats` branch

## Local preview

1. Install Ruby, Bundler, and the Jekyll build tools listed in the [Jekyll installation guide](https://jekyllrb.com/docs/installation/).
2. From the repository root, run:

```bash
bundle install
bash run_server.sh
```

3. Open [http://127.0.0.1:23224](http://127.0.0.1:23224).

`run_server.sh` starts Jekyll with live reload on port **23224**.

## Citation updates

A scheduled GitHub Action fetches Google Scholar citation data. If Scholar blocks the crawler or returns incomplete data, the job fails and the previous `google-scholar-stats` files stay in place.

Set the repository secret `GOOGLE_SCHOLAR_ID` to the Scholar user id (`JJEEfUIAAAAJ`).

GitHub Actions shared IPs are often blocked by Google Scholar (`HTTP 403`). When that happens, refresh the stats from your own machine:

```bash
bash google_scholar_crawler/update_local.sh
```

The script runs `google_scholar_crawler/main.py`, checks that the JSON is valid, and pushes only `gs_data.json` and `gs_data_shieldsio.json` to `origin/google-scholar-stats` from a temporary worktree. Your current branch is left untouched. `GOOGLE_SCHOLAR_ID` defaults to the id in `_config.yml` (`JJEEfUIAAAAJ`). If your shell already exports `HTTP_PROXY` or `HTTPS_PROXY`, the crawler uses them.

## Template credit

This site is based on [AcadHomepage](https://github.com/RayeRen/acad-homepage.github.io) by Yi Ren, with later layout changes for this homepage. Font Awesome, Minimal Mistakes, and Academic Pages are used under their respective licenses.
