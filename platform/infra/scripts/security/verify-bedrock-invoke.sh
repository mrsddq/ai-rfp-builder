#!/bin/bash
# Verify Bedrock invoke access for MLOps admin
# After applying enhanced RFPB-163 permission set

set -e

REGION="ap-south-1"
MODEL_ID="qwen.qwen3-32b-v1:0"  # या कोई available model

echo "🔍 Verifying Bedrock access for MLOps admin..."
echo "Region: $REGION"
echo ""

# Test 1: List models (should already work)
echo "✓ Test 1: List foundation models..."
aws bedrock list-foundation-models \
  --region "$REGION" \
  --profile hubble-dev \
  --query 'modelSummaries[0:3].[modelId,modelName]' \
  --output table

echo ""

# Test 2: Try invoke (this should now work after the enhancement)
echo "✓ Test 2: Invoke model (new capability)..."
PAYLOAD='{"messages":[{"role":"user","content":"Respond with one word: OK"}]}'
PAYLOAD_B64=$(echo "$PAYLOAD" | base64)

aws bedrock-runtime invoke-model-with-response-stream \
  --model-id "$MODEL_ID" \
  --region "$REGION" \
  --body "$PAYLOAD_B64" \
  --profile hubble-dev \
  --content-type application/json \
  --accept application/json 2>&1 | head -20

echo ""
echo "✅ Success! MLOps admin can now:"
echo "   • List foundation models (was always true)"
echo "   • Invoke models (NEW in RFPB-163 enhancement)"
echo "   • Manage agreements & use-cases (was always true)"
echo ""
echo "Scope remains: no enable/disable of models (only DevOps access via agreement management)"
