#!/usr/bin/env bash
# Starts a local LiteLLM proxy translating Anthropic /v1/messages requests
# from Claude Code into Google Gemini API calls (supports vision + tools).
set -euo pipefail

if [ -z "${GEMINI_API_KEY:-}" ]; then
  echo "::error::LLM_API_KEY secret (Gemini API key) is required when llm_base_url=gemini"
  exit 1
fi

TARGET_MODEL="${MODEL:-gemini-2.5-flash}"
case "$TARGET_MODEL" in
  gemini/*) LITELLM_MODEL="$TARGET_MODEL" ;;
  *)        LITELLM_MODEL="gemini/$TARGET_MODEL" ;;
esac

python3 -m pip install -q --break-system-packages 'litellm[proxy]' 2>/dev/null || \
  python3 -m pip install -q 'litellm[proxy]'

cat > /tmp/litellm_gemini.yaml <<YAML
model_list:
  - model_name: "*"
    litellm_params:
      model: ${LITELLM_MODEL}
      api_key: os.environ/GEMINI_API_KEY
litellm_settings:
  drop_params: true
general_settings:
  master_key: sk-gemini-local
YAML

nohup litellm --config /tmp/litellm_gemini.yaml --host 127.0.0.1 --port 4000 \
  >/tmp/litellm.log 2>&1 </dev/null &

for i in $(seq 1 45); do
  if curl -sf http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
    echo "Gemini proxy ready on 127.0.0.1:4000 -> ${LITELLM_MODEL}"
    exit 0
  fi
  sleep 1
done

echo "::error::LiteLLM Gemini proxy did not become ready within 45s"
tail -n 30 /tmp/litellm.log || true
exit 1
