# FaceFusion 3.9.2 Serverless GPU Worker & Studio Demo

一套 **零闲置成本、零对象存储依赖、前后端彻底解耦** 的 Serverless GPU 换脸方案，基于 **FaceFusion 3.9.2**（CUDA 12.8 / cuDNN 9 / Ubuntu 24.04 / Python 3.12）与 **FastAPI** 封装，支持 **720p 30fps 视频换脸** 与 **高清图片换脸**。

- **在线演示站（前端）**：[https://swap.lossy.top](https://swap.lossy.top)
- **开源仓库**：[https://github.com/CodingLossy/facefusion-3.9-worker](https://github.com/CodingLossy/facefusion-3.9-worker)

---

## 核心特性

- **零闲置成本**：面向阿里云函数计算 FC 3.0 GPU 设计，配置 `最小实例数 = 0` 且关闭延时释放后，无请求时零费用，仅在实际推理时按秒计费。
- **纯二进制流直出，不依赖 OSS**：支持本地文件拖拽上传与公网 URL 双模式输入，使用 1 MB 分块流式读写，成片以二进制流直接返回浏览器内存预览并下载，请求结束立即清理容器临时目录。
- **视频 / 图片双模型分流 + 环境变量热切换**：
  - 视频换脸默认 `inswapper_128_fp16` + `2dfan4`（吃满 Tesla FP16 算力，兼顾速度与五官还原度）。
  - 图片换脸默认 `alphaface_256`（256 原生分辨率融合），也可在 FC 控制台通过 `IMAGE_SWAPPER_MODEL=inswapper_128_fp16` 一键切换，无需重打镜像。
- **可选输出格式与画幅**：
  - 视频：固定标准化为 720p 30fps，支持 `mp4` / `mov` / `mkv` / `webm` 与 `auto` / `landscape` / `portrait` 画幅方向。
  - 图片：支持 `jpg` / `png` / `webp`。
- **前后端彻底解耦**：访客可以直接打开在线演示站 [https://swap.lossy.top](https://swap.lossy.top)，在右上角填入自己的后端地址与 Token 即可使用；配置仅保存在本地浏览器 `localStorage`，请求直连各自后端，互不消耗额度。

---

## 架构概览

```text
浏览器 (https://swap.lossy.top · Cloudflare Workers 静态托管)
   │  直连 POST /internal/swap-* （绕开代理超时，仅本地保存 Token）
   ▼
阿里云函数计算 FC 3.0 (GPU Tesla 16GB · 最小实例数 0 · 端口 9000)
   ├── FFmpeg 标准化输入（视频 720p30 CFR / 图片 JPEG）
   ├── FaceFusion 3.9.2 CUDA 推理（视频 inswapper_128_fp16 / 图片 alphaface_256）
   └── 1 MB 分块流式返回二进制结果 → 结束立即删除 /work 临时目录
```

---

## 快速部署指南

> **使用方式说明**：前端界面无需单独部署，直接打开 [https://swap.lossy.top](https://swap.lossy.top) 填入自己的后端服务地址与 Token 即可使用；后端 GPU 服务需要按以下步骤部署到你自己的阿里云 FC 3.0（或任意带 NVIDIA GPU 的 Linux 服务器）。

### 方式 A：国内按量/抢占式 ECS 极速构建（推荐，约 5–8 分钟）

在同地域（例如华南 1 深圳）临时购买一台 2 vCPU / 4 GiB / 60 GiB 云盘 / 100 Mbps 按量带宽的抢占式 ECS（成本约几元，推完镜像即可释放）：

```bash
# 1. 拉取仓库
git clone https://github.com/CodingLossy/facefusion-3.9-worker.git /opt/ff39
cd /opt/ff39

# 2. 小内存机器建议限制并发上传层数，避免推送时 containerd 超时
cat > /etc/docker/daemon.json <<'EOF'
{
  "max-concurrent-uploads": 1
}
EOF
systemctl restart containerd docker

# 3. 登录你自己的阿里云 ACR 镜像仓库
docker login --username=<你的ACR用户名> <你的ACR仓库域名>

# 4. 构建并推送（内置 hf-mirror.com 国内镜像满速拉取轻量模型）
IMAGE=<你的ACR仓库域名>/<命名空间>/<仓库名>:3.9.2-720p30-v1
docker build -t "$IMAGE" .
docker push "$IMAGE"
```

### 方式 B：GitHub Actions 自动构建

1. Fork 本仓库到你的 GitHub 账号。
2. 在仓库 **Settings -> Secrets and variables -> Actions** 中配置 4 个 Secrets：
   - `ACR_REGISTRY`：镜像仓库域名（如 `crpi-xxxxxxxx.cn-shenzhen.personal.cr.aliyuncs.com`）
   - `ACR_USERNAME`：镜像仓库登录用户名
   - `ACR_PASSWORD`：镜像仓库固定密码
   - `ACR_IMAGE_REPO`：完整镜像路径（`<域名>/<命名空间>/<仓库名>`）
3. 打开 **Actions -> `Build and Push FaceFusion 3.9.2 GPU Image` -> Run workflow** 触发构建推送。

---

## 阿里云 FC 3.0 推荐配置

| 配置项 | 推荐值 | 说明 |
| :--- | :--- | :--- |
| 运行环境 | 自定义容器 | 选择刚推送的镜像标签 |
| GPU 规格 | Tesla 系列 16 GB 显存 / 4 vCPU / 16 GB 内存 / 10 GB 磁盘 | 按需弹性计费 |
| 监听端口 | `9000` | 与 `Dockerfile` 中 `uvicorn` 端口一致 |
| 执行超时 | `600` 秒 | 留足长视频处理时间 |
| 单实例并发度 | `1` | 避免单卡同时跑多任务导致显存溢出 |
| 最小实例数 | `0` | 闲置零费用 |
| 延时释放弹性实例 | 关闭 | 请求结束立刻回收，避免多余计费 |
| HTTP 触发器方法 | 勾选 `GET`、`POST`、`OPTIONS` | 前端跨域预检必须放行 `OPTIONS` |

### 环境变量

| 变量名 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `INTERNAL_API_TOKEN` | 空（不鉴权） | 强烈建议设置随机 ASCII 字符串，前端填在 `X-Internal-Token` |
| `ENABLE_CORS` | `0` | 设为 `1` 允许浏览器前端跨域调用 |
| `VIDEO_SWAPPER_MODEL` | `inswapper_128_fp16` | 视频换脸模型（可改 `alphaface_256`） |
| `IMAGE_SWAPPER_MODEL` | `alphaface_256` | 图片换脸模型（追求高五官相似度可改 `inswapper_128_fp16`） |
| `FACE_LANDMARKER_MODEL` | `2dfan4` | 关键点模型（可改 `hrffa`） |
| `DEBUG_ERRORS` | `0` | 仅排障时临时设为 `1`，正常使用保持 `0` |

---

## API 接口一览

| 接口 | 方法 | 说明 |
| :--- | :--- | :--- |
| `/health` | `GET` | 健康检查，返回当前版本与生效的模型名 |
| `/internal/swap-upload` | `POST` (`multipart/form-data`) | 上传 `face` + `video`，可选 `output_format` / `orientation`，流式返回视频 |
| `/internal/swap-url` | `POST` (`application/json`) | 传入 `face_url` + `video_url`，流式返回视频 |
| `/internal/swap-image-upload` | `POST` (`multipart/form-data`) | 上传 `face` + `target`，可选 `output_format`，流式返回图片 |
| `/internal/swap-image-url` | `POST` (`application/json`) | 传入 `face_url` + `target_url`，流式返回图片 |

---

## 自托管前端 Demo（可选）

仓库内已包含 Cloudflare Workers Static Assets 配置文件 [wrangler.jsonc](wrangler.jsonc)，直接将本仓库关联到 Cloudflare Workers 即可零成本托管 `demo/` 目录；也可以双击本地 `demo/index.html` 直接在浏览器中使用。

如需启用保存文件时的自愿赞赏收款码弹窗，将个人收款码图片保存为 `demo/sponsor-wechat.jpg` 与 `demo/sponsor-alipay.jpg` 并推送即可自动生效。

---

## 许可证与合规声明

- 本仓库封装代码（`app.py`、`Dockerfile`、`demo/index.html` 等）按 MIT 协议开源，仓库本身不包含任何模型权重。
- 构建镜像时拉取的 FaceFusion 3.9.2 及各第三方预训练模型权重遵循其各自上游许可证（部分 InsightFace 权重仅限非商业研究使用，部分检测模型采用 AGPL-3.0）。正式商用前请确认已取得对应上游商业授权，并遵守当地深度合成与肖像权相关法律法规。
