_: {
  imports = [
    (import ./common.nix)
    (import ./agents.hm.module.nix)
    (import ./skills.nix)
    (import ./magicless-agents.nix)
    (import ./madr-skillz.nix)
    (import ./formatters.nix)
    (import ./mcp.nix)
    (import ./plugins)
  ];
}