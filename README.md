# FaceFusion 3.9.2 Serverless GPU Worker（GitHub Actions 自动构建版）

基于 **FaceFusion 3.9.2**（CUDA 12.8 / cuDNN 9 / Ubuntu 24.04 / Python 3.12）的轻量无状态换脸 HTTP 服务，支持 **GitHub Actions 一键自动构建并推送到阿里云 ACR / 任意私有镜像仓库**，无需本地或额外购买 ECS 打包。

## 相比 3.0.0 的升级点

- **换脸与追踪模型升级**：默认使用 3.9.0 新增的 `alphaface_256`（256 原生分辨率）+ `hrffa`（大角度人脸关键点），并可在触发 GitHub Actions 时按需切换 `hyperswap_1a_256` / `inswapper_128_fp16` / `2dfan4`。
- **多帧感知与抗抖动**：利用 FaceFusion 3.5+ 引入的 Face Tracker 与多帧架构提升转头与模糊帧稳定性。
- **全功能流式输出**：支持视频（固定 720p 30fps，可选 `mp4` / `mov` / `mkv` / `webm`）与图片（可选 `jpg` / `png` / `webp`），支持拖拽二进制流直传与公网 URL 双输入，不落云盘。

---

## 一、GitHub Actions 流水线使用步骤（3 步出镜像）

### 第 1 步：推送本仓库到 GitHub
```cmd
cd D:\yxb\.gemini\antigravity\facefusion-3.9-worker
git init
git branch -M main
git config user.name "<你的GitHub用户名>"
git config user.email "<你的GitHub匿名邮箱>"
git add .
git commit -m "feat: FaceFusion 3.9.2 serverless GPU worker with GitHub Actions"
git remote add origin https://github.com/<你的用户名>/<你的仓库名>.git
git push -u origin main
```

### 第 2 步：在 GitHub 仓库配置 4 个 Secrets
打开仓库页面 -> **Settings -> Secrets and variables -> Actions -> New repository secret**，添加以下 4 项（均加密存储，不暴露在代码中）：

| Secret 名称 | 填写内容示例 |
| :--- | :--- |
| `ACR_REGISTRY` | `crpi-xxxxxxxx.cn-shenzhen.personal.cr.aliyuncs.com` |
| `ACR_USERNAME` | 你的阿里云 ACR 登录用户名 |
| `ACR_PASSWORD` | 你的阿里云 ACR 固定密码 |
| `ACR_IMAGE_REPO` | `crpi-xxxxxxxx.cn-shenzhen.personal.cr.aliyuncs.com/<命名空间>/<仓库名>` |

### 第 3 步：一键触发构建并推送
打开仓库页面 -> **Actions** -> 左侧选择 **`Build and Push FaceFusion 3.9.2 GPU Image`** -> 点击右上角 **Run workflow**：
- `image_tag`：填新标签（如 `3.9.2-720p30-v1`，不要覆盖 FC 正在使用的旧标签）
- `face_swapper_model`：默认 `alphaface_256`（也可改为 `hyperswap_1a_256` 或 `inswapper_128_fp16`）
- `face_landmarker_model`：默认 `hrffa`（也可改为 `2dfan4`）

等待 Actions 跑绿后，直接在阿里云函数计算 FC 3.0 控制台点击 **修改镜像** 选中新标签即可生效。

---

## 二、FC 3.0 部署与接口说明

- **FC 推荐配置**：GPU Tesla 16 GB 显存 / 4 vCPU / 16 GB 内存 / 10 GB 磁盘，端口 `9000`，超时 `600` 秒，**单实例并发度 `1`**，**最小实例数 `0`**，**延时释放弹性实例关闭**。
- **环境变量**：`INTERNAL_API_TOKEN`（接口鉴权）、`ENABLE_CORS=1`（前端 Demo 跨域）。
- **核心接口**：
  - `GET /health`：返回版本与当前加载的模型名
  - `POST /internal/swap-url` / `POST /internal/swap-upload`：视频 720p30 换脸（可选 `output_format`: `mp4`/`mov`/`mkv`/`webm`，`orientation`: `auto`/`landscape`/`portrait`）
  - `POST /internal/swap-image-url` / `POST /internal/swap-image-upload`：图片换脸（可选 `output_format`: `jpg`/`png`/`webp`）

---

## 三、许可证与合规声明

- 本仓库封装代码按 MIT 协议开源，不含模型权重。
- 构建期下载的 FaceFusion 3.9.2 及各第三方预训练模型权重遵循其各自上游许可证（部分权重仅限非商业研究使用或采用 AGPL-3.0）。正式商用前请确认已取得对应上游商业授权并满足当地深度合成合规要求。
