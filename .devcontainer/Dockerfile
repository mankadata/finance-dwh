# Base: Python 3.12 dev container on Debian 12 (bookworm)
FROM mcr.microsoft.com/devcontainers/python:1-3.12-bookworm

# The base image ships a Yarn apt repository with an outdated signing key,
# which breaks apt-get update (and every feature install). We don't use Yarn.
RUN rm -f /etc/apt/sources.list.d/yarn*