FROM ubuntu:24.04
RUN apt-get update \
    && apt-get install -y --no-install-recommends bind9 bind9-dnsutils \
    && rm -rf /var/lib/apt/lists/*
CMD ["named", "-g", "-u", "bind"]
