# Image for the migrations Job (gitops/base/migrations): dbmate plus your SQL migrations.
#   docker build -f db-migrations.Dockerfile -t <registry>/db-migrations:<tag> .
FROM ghcr.io/amacneil/dbmate:2.38.2
COPY db/migrations /migrations
USER 65532:65532
ENTRYPOINT ["dbmate"]
