# A system to build the engine in, for distributions other than Arch. The date pins every package.
#   podman build -t anyon-build .
#   podman run -it --rm --userns=keep-id -e HOME -v "$HOME:$HOME" -w "$PWD" anyon-build tools/setup.sh     then the same with tools/build.sh
# The engine then runs outside the container, on a system whose glibc is not older than this one's.
FROM docker.io/library/archlinux:base-devel
RUN echo 'Server=https://archive.archlinux.org/repos/2026/12/20/$repo/os/$arch' >/etc/pacman.d/mirrorlist
COPY tools/setup.packages /tmp/setup.packages
RUN pacman -Syyuu --noconfirm && grep -v '^#' /tmp/setup.packages | pacman -S --needed --noconfirm - && pacman -Scc --noconfirm
