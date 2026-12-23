# groHMM 1.39.0 with the Blood dgamma cache, layered on nf-core/nascent's groHMM image.
# Build with Wave from a pinned commit of this repository:
#   GROHMM_REV=<commit of edmundmiller/groHMM containing this file>
# Stage 1 builds the Blood static archive on a regular glibc distribution (Blood links against
# the system libc). Stage 2 rebuilds groHMM in place with conda's own compiler, and refuses to
# finish unless the cached build reproduces stock groHMM byte for byte on blood/validate/regression.R.
ARG GROHMM_REV

FROM ubuntu:24.04 AS blood
ARG GROHMM_REV
RUN apt-get update -qq \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
      clang-18 lld-18 libc6-dev curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*
# BLOOD_CPU=generic: no AVX2 (Blood's x86 default), so the image runs on any x86-64 CPU.
ENV PATH=/usr/lib/llvm-18/bin:$PATH BLOOD_CC=clang-18 BLOOD_CPU=generic HOME=/root
RUN curl -fsSL --retry 5 -o /tmp/blood.tar.gz \
      https://github.com/anomalyco/blood/releases/download/v0.0.19/blood-0.0.19-linux-x86_64.tar.gz \
 && echo "1ed9c1a22f26a5de04901a0cd2ac4e5dc86fc74dc1151231d30cc01f88a1b9c8  /tmp/blood.tar.gz" | sha256sum -c - \
 && mkdir /opt/blood && tar -xzf /tmp/blood.tar.gz -C /opt/blood && rm /tmp/blood.tar.gz
RUN test -n "$GROHMM_REV" && mkdir /src \
 && curl -fsSL --retry 5 "https://github.com/edmundmiller/groHMM/archive/${GROHMM_REV}.tar.gz" \
    | tar -xz --strip-components=1 -C /src
WORKDIR /src/blood/gamma_cache
RUN /opt/blood/blood test && /opt/blood/blood check && mkdir /out \
 && /opt/blood/blood build . --emit staticlib --release \
      --emit-header /out/gamma_cache.h -o /out/libgamma_cache.a

FROM community.wave.seqera.io/library/grohmm:833aa94cad4202ac
ARG GROHMM_REV
COPY --from=blood /src /tmp/groHMM
COPY --from=blood /out /tmp/gamma_cache
RUN Rscript /tmp/groHMM/blood/validate/regression.R /tmp/stock.rds \
 && GAMMA_CACHE_PREBUILT=/tmp/gamma_cache R CMD INSTALL --no-docs --no-html /tmp/groHMM \
 && Rscript -e 'library(groHMM); stopifnot(packageVersion("groHMM") == "1.39.0"); invisible(getNativeSymbolInfo("grohmm_gamma_cache_get", "groHMM"))' \
 && Rscript /tmp/groHMM/blood/validate/regression.R /tmp/cached.rds \
 && cmp /tmp/stock.rds /tmp/cached.rds \
 && rm -rf /tmp/groHMM /tmp/gamma_cache /tmp/stock.rds /tmp/cached.rds
LABEL org.opencontainers.image.source="https://github.com/edmundmiller/groHMM" \
      org.opencontainers.image.revision="${GROHMM_REV}" \
      org.opencontainers.image.description="groHMM 1.39.0 with the Blood dgamma cache (nf-core/nascent#249)"
