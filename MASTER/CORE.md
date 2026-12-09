# Core map

- [MASTER](README.md): constitution, repair, agent runtime and shared contracts.
- [RAILS](../RAILS/README.md): web applications and shared engine.
- [OPENBSD](../OPENBSD/README.md): infrastructure and deployment.
- [STUDIO](../STUDIO/README.md): music, photography and film.
- [BIZ](../BIZ/README.md): plans, proposals and documents.

[constitution.yml](constitution.yml) alone governs, including its elaborations.
[laws.yml](laws.yml) is a generated reading view. Runtime and behavioral proof live in bin/, lib/
and test/. contracts/ owns cross-tree interfaces.
[DIGEST.md](DIGEST.md) is the generated law index for constrained contexts.

data/tokens.yml owns shared design values, not product palettes.
data/law_evidence.yml guides evidence. tools/design_tokens.rb projects design
values; tools/rails/build_all_css.rb builds and checks stylesheets off-host.

[Operator guide](OPERATOR.md) and [backlog](TODO.md). VERSION records the repository version.

Root .github/, .cursor/ and .githooks/ serve native integration.
