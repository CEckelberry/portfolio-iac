#!/usr/bin/env bash
# Run after `terraform apply` to create Cloud Run domain mappings.
# GCP will return CNAME targets — paste them into terraform/variables.tf
# as web_cname_target and api_cname_target, then re-apply.

set -euo pipefail

PROJECT="exalted-kit-496514-s1"
REGION="us-west1"

echo "==> Creating domain mapping for cole-eckelberry.com (web)"
gcloud run domain-mappings create \
  --service portfolio-web \
  --domain cole-eckelberry.com \
  --project "$PROJECT" \
  --platform managed \
  --region "$REGION"

echo ""
echo "==> Creating domain mapping for api.cole-eckelberry.com (api)"
gcloud run domain-mappings create \
  --service portfolio-api \
  --domain api.cole-eckelberry.com \
  --project "$PROJECT" \
  --platform managed \
  --region "$REGION"

echo ""
echo "==> Current domain mapping status:"
gcloud run domain-mappings list \
  --project "$PROJECT" \
  --platform managed \
  --region "$REGION"

echo ""
echo "Copy the CNAME targets above into terraform/variables.tf:"
echo "  web_cname_target  = \"<target for cole-eckelberry.com>\""
echo "  api_cname_target  = \"<target for api.cole-eckelberry.com>\""
echo "Then run: terraform apply"
