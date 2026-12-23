#!/usr/bin/env bash
set -euo pipefail

# Pinned to v1.13.8 because sherpa-onnx v2.0.0+ removed built-in espeak-ng and
# piper-phonemize required by Kokoro and Piper English storytelling voice packs.
SHERPA_VERSION="v1.13.8"
ORT_VERSION="1.28.2"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
VENDOR_DIR="${ROOT_DIR}/Vendor"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

mkdir -p "${VENDOR_DIR}"

if [ ! -d "${VENDOR_DIR}/sherpa-onnx.xcframework" ]; then
  echo "Downloading sherpa-onnx ${SHERPA_VERSION} static iOS XCFramework..."
  SHERPA_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/sherpa-onnx-${SHERPA_VERSION}-ios-static.xcframework.zip"
  curl -fL --retry 3 -o "${TMP_DIR}/sherpa-onnx.zip" "${SHERPA_URL}"
  unzip -q -o "${TMP_DIR}/sherpa-onnx.zip" -d "${TMP_DIR}/sherpa"
  mv "${TMP_DIR}/sherpa/sherpa-onnx.xcframework" "${VENDOR_DIR}/sherpa-onnx.xcframework"
else
  echo "sherpa-onnx.xcframework already present."
fi

if [ ! -d "${VENDOR_DIR}/onnxruntime.xcframework" ]; then
  echo "Downloading ONNX Runtime ${ORT_VERSION} static iOS XCFramework..."
  ORT_URL="https://github.com/csukuangfj/onnxruntime-libs/releases/download/v${ORT_VERSION}/onnxruntime-ios-static-xcframework-${ORT_VERSION}.xcframework.zip"
  curl -fL --retry 3 -o "${TMP_DIR}/onnxruntime.zip" "${ORT_URL}"
  unzip -q -o "${TMP_DIR}/onnxruntime.zip" -d "${TMP_DIR}/ort"
  mv "${TMP_DIR}/ort/onnxruntime.xcframework" "${VENDOR_DIR}/onnxruntime.xcframework"
else
  echo "onnxruntime.xcframework already present."
fi

if [ ! -d "${VENDOR_DIR}/sherpa-onnx.xcframework" ]; then
  echo "ERROR: Vendor/sherpa-onnx.xcframework missing after extraction." >&2
  exit 1
fi

if [ ! -d "${VENDOR_DIR}/onnxruntime.xcframework" ]; then
  echo "ERROR: Vendor/onnxruntime.xcframework missing after extraction." >&2
  exit 1
fi

echo "Verified iOS XCFrameworks in ${VENDOR_DIR}:"
ls -la "${VENDOR_DIR}"
