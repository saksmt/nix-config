let
  plusDefault =
    moduleSet:
    moduleSet
    // {
      default = {
        imports = builtins.attrValues moduleSet;
      };
    };
in
{
  nixosModules = plusDefault (import ./nixos);
  homeModules = plusDefault (import ./hm);
  darwinModules = plusDefault (import ./darwin);
}
