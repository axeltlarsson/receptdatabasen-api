{ pkgs, ... }:
pkgs.postgresql_19.withPackages (ps: [ (ps.plpython3.withPackages (py: [ py.webauthn ])) ])
