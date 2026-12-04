FROM ubuntu:22.04
RUN apt-get update \
    && apt-get install -y --no-install-recommends glusterfs-server glusterfs-cli glusterfs-client \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /bricks /mnt/data
CMD ["glusterd", "-N"]
