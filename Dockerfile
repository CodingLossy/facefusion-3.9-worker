ARG BASE_IMAGE=nvcr.io/nvidia/cuda:12.8.1-cudnn-runtime-ubuntu24.04
FROM ${BASE_IMAGE}

ARG FF_VERSION=3.9.2
ARG FACE_DETECTOR_MODEL=yolo_face
ARG FACE_LANDMARKER_MODEL=hrffa
ARG FACE_SWAPPER_MODEL=alphaface_256

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility,video \
    VIRTUAL_ENV=/opt/venv \
    PATH="/opt/venv/bin:${PATH}" \
    WORK_ROOT=/work \
    HOME=/home/worker \
    FACE_DETECTOR_MODEL=${FACE_DETECTOR_MODEL} \
    FACE_LANDMARKER_MODEL=${FACE_LANDMARKER_MODEL} \
    FACE_SWAPPER_MODEL=${FACE_SWAPPER_MODEL}

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl ffmpeg git libgl1 libglib2.0-0 zlib1g \
      python3 python3-venv python3-pip \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 worker \
    && useradd --uid 10001 --gid 10001 --create-home --shell /usr/sbin/nologin worker \
    && install -d -m 0700 -o worker -g worker /work \
    && python3 -m venv /opt/venv \
    && /opt/venv/bin/python -m pip install --upgrade pip

WORKDIR /app

RUN git clone --depth 1 --branch "${FF_VERSION}" https://github.com/facefusion/facefusion.git /app/facefusion \
    && rm -rf /app/facefusion/.git \
    && cd /app/facefusion \
    && (/opt/venv/bin/python install.py cuda@12 --skip-conda || /opt/venv/bin/python install.py --onnxruntime cuda --skip-conda) \
    && /opt/venv/bin/python -m pip install "fastapi>=0.115,<1" "uvicorn>=0.30,<1" "pydantic>=2,<3" "python-multipart>=0.0.9" \
    && /opt/venv/bin/python -m pip check

# 构建期预下载当前选中管线所需的官方模型并校验 CLI 参数（不下载全量冗余模型）
RUN cd /app/facefusion \
    && ffmpeg -v error -f lavfi -i color=c=white:s=256x256:d=0.1 -frames:v 1 -y /tmp/dummy.jpg \
    && (/opt/venv/bin/python facefusion.py headless-run \
         --source-paths /tmp/dummy.jpg \
         --target-path /tmp/dummy.jpg \
         --output-path /tmp/dummy_out.jpg \
         --jobs-path /tmp/ff_init_jobs \
         --processors face_swapper \
         --face-detector-model "${FACE_DETECTOR_MODEL}" \
         --face-landmarker-model "${FACE_LANDMARKER_MODEL}" \
         --face-detector-size 640x640 \
         --face-detector-score 0.45 \
         --face-landmarker-score 0.4 \
         --face-selector-mode one \
         --face-selector-order large-small \
         --face-mask-types box occlusion \
         --face-mask-blur 0.4 \
         --face-swapper-model "${FACE_SWAPPER_MODEL}" \
         --video-memory-strategy tolerant \
         --execution-providers cpu || true) \
    && test -s "/app/facefusion/.assets/models/${FACE_SWAPPER_MODEL}.onnx" \
    && ls -lh /app/facefusion/.assets/models \
    && rm -rf /tmp/dummy.jpg /tmp/dummy_out.jpg /tmp/ff_init_jobs \
    && chown -R 10001:10001 /app/facefusion/.assets

# 追加预下载轻量视频换脸模型（走国内 hf-mirror.com 满速拉取，复用上方缓存层）
ARG MODEL_MIRROR=https://hf-mirror.com/facefusion/models-3.0.0/resolve/main
RUN set -eux \
    && mkdir -p /app/facefusion/.assets/models \
    && cd /app/facefusion/.assets/models \
    && curl -fL --retry 3 "${MODEL_MIRROR}/2dfan4.onnx" -o 2dfan4.onnx && printf 'a948738e' > 2dfan4.hash \
    && curl -fL --retry 3 "${MODEL_MIRROR}/arcface_w600k_r50.onnx" -o arcface_w600k_r50.onnx && printf '1f5fefb8' > arcface_w600k_r50.hash \
    && curl -fL --retry 3 "${MODEL_MIRROR}/inswapper_128_fp16.onnx" -o inswapper_128_fp16.onnx && printf '32500ff1' > inswapper_128_fp16.hash \
    && ls -lh /app/facefusion/.assets/models \
    && chown -R 10001:10001 /app/facefusion/.assets

ENV FACE_LANDMARKER_MODEL=2dfan4 \
    VIDEO_SWAPPER_MODEL=inswapper_128_fp16 \
    IMAGE_SWAPPER_MODEL=alphaface_256

COPY app.py /app/app.py
USER 10001:10001
EXPOSE 9000
CMD ["/opt/venv/bin/python","-m","uvicorn","app:app","--host","0.0.0.0","--port","9000","--workers","1","--limit-concurrency","8"]
