# Core map

- [MASTER](README.md): constitution, repair, agent runtime and shared contracts.
- [RAILS](../RAILS/README.md): web applications and shared engine.
- [OPENBSD](../OPENBSD/README.md): infrastructure and deployment.
- [STUDIO](../STUDIO/README.md): music, photography and film.
- [BIZ](../BIZ/README.md): plans, proposals and documents.

[constitution.yml](constitution.yml) governs; [laws.yml](laws.yml)
holds full statements for some of its laws. Runtime and behavioral proof live in bin/, lib/
and test/. contracts/ owns cross-tree interfaces.
[DIGEST.md](DIGEST.md) is the generated one-line law index for constrained
contexts; regenerate it with `ruby MASTER/bin/master agent-contracts --write`.

data/tokens.yml owns shared design values, not product palettes.
data/law_evidence.yml guides evidence. tools/design_tokens.rb projects design
values; tools/rails/build_all_css.rb builds and checks stylesheets off-host.

[Operator guide](OPERATOR.md), [backlog](TODO.md), [proposals](PROPOSALS/)
(unadmitted). VERSION records the repository version.

Root .github/, .cursor/ and .githooks/ serve native integration.
