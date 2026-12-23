# The Keel image's packages (keel/deps.bst) plus the os-release and the bootc
# file system layout. This takes the place of Dakota's
# oci/layers/bluefin-stack.bst, so it repeats that stack's os-release and
# integration commands (the bootc layout). Compare them again when you move
# the Dakota pin (docs/base-image.md).
kind: stack

depends:
  - keel/deps.bst
  - keel/os-release.bst

public:
  bst:
    integration-commands:
      # From Dakota's oci/layers/bluefin-stack.bst (without the gaming,
      # zram and zswap lines: Keel ships none of those packages).
      - rm -rfv /boot /run

      # Required for bootc to create the image
      - mkdir /boot
      - mkdir /run
      - mkdir /sysroot
      - mkdir /sysroot/ostree

      # Remove link paths first: ln -s nests inside an existing directory.
      - rm -rfv /home /root /opt /mnt /srv /var /ostree /usr/local
      # Mount points for bind mounts
      - mkdir /home /root
      - mkdir -p /var/home /var/roothome /var/opt /var/mnt /var/srv /var/tmp
      # Relative targets: bootc container lint rejects absolute ones.
      - ln -sT sysroot/ostree /ostree
      - ln -sT var/opt /opt
      - ln -sT var/mnt /mnt
      - ln -sT var/srv /srv
      - ln -sT ../var/usrlocal /usr/local

      - touch /etc/machine-id
