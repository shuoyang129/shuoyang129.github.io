# 杨硕 — 学术主页

这是 **杨硕（Shuo Yang）** 的个人学术主页仓库。杨硕现任深圳北理莫斯科大学副教授。

- 英文页：[https://shuoyang129.github.io/](https://shuoyang129.github.io/)
- 中文页：[https://shuoyang129.github.io/zh/](https://shuoyang129.github.io/zh/)
- 仓库：[shuoyang129/shuoyang129.github.io](https://github.com/shuoyang129/shuoyang129.github.io)
- [English README](../README.md)

主页研究方向为计算机视觉、视觉与语言、具身智能。

## 目录说明

- `_pages/about.md`、`_pages/about-zh.md`：中英文首页内容
- `_data/publications.yml`：中英文共用的论文列表
- `_config.yml`：站点标题、描述、作者信息与统计配置
- `google_scholar_crawler/`：通过 GitHub Action 更新 `google-scholar-stats` 分支上的引用数据

## 本地预览

1. 按 [Jekyll 安装说明](https://jekyllrb.com/docs/installation/) 安装 Ruby、Bundler 及相关构建工具。
2. 在仓库根目录运行：

```bash
bundle install
bash run_server.sh
```

3. 打开 [http://127.0.0.1:23224](http://127.0.0.1:23224)。

`run_server.sh` 会在 **23224** 端口启动带实时刷新的 Jekyll 服务。

## 引用数据更新

定时 GitHub Action 会抓取 Google Scholar 引用数据。如果 Scholar 拦截请求，或返回空数据、不完整数据，任务会失败，并保留上一次有效的 `google-scholar-stats` 文件。

仓库密钥 `GOOGLE_SCHOLAR_ID` 应设置为 Scholar 用户 ID（`JJEEfUIAAAAJ`）。

GitHub Actions 的共享出口 IP 经常被 Google Scholar 拦截（`HTTP 403`）。这时可以在自己的电脑上运行：

```bash
bash google_scholar_crawler/update_local.sh
```

脚本会调用 `google_scholar_crawler/main.py`，确认 JSON 有效后，用临时 worktree 只把 `gs_data.json` 和 `gs_data_shieldsio.json` 推送到 `origin/google-scholar-stats`，不会改动你当前所在的分支。未设置 `GOOGLE_SCHOLAR_ID` 时，默认使用 `_config.yml` 中的 ID（`JJEEfUIAAAAJ`）。如果当前 shell 已设置 `HTTP_PROXY` 或 `HTTPS_PROXY`，爬虫会直接使用。

## 模板说明

本站基于 Yi Ren 的 [AcadHomepage](https://github.com/RayeRen/acad-homepage.github.io) 搭建，并在此基础上调整了页面布局。页面还使用了 Font Awesome、Minimal Mistakes 与 Academic Pages，分别遵循其原有许可证。
