# pub6

MASTER, RAILS, OPENBSD, STUDIO and BIZ form the complete successor repository. MASTER owns the constitution and runtime; the four sibling trees own their products.

- [MASTER](MASTER/README.md): constitutional agent, runtime and [playbook](MASTER/PLAYBOOK.md).
- [RAILS](RAILS/README.md): applications.
- [OPENBSD](OPENBSD/README.md): host configuration and deployment.
- [STUDIO](STUDIO/README.md): creative tools.
- [BIZ](BIZ/README.md): business documents.

From the repository root: `MASTER/bin/master status`, `MASTER/bin/master check MASTER`, or `MASTER/bin/master fix RAILS OPENBSD STUDIO BIZ`. Run core tests with `rake -f MASTER/Rakefile test`.

## Migration status

The existing pub6 runtime and cargo development histories are now integrated. The four product trees retain their exact Git tree identities at the reconciliation baseline. The portable constitution, reference, playbook and stronger receipt checker are retained under MASTER/. The complete pub5 TODO.md is imported without modification. All 16 changed product paths since the pub5 port baseline have been accounted for: 15 match the current pub5 blobs exactly; BIZ/README.md retains the v6 rewrite and already includes the pub5 heading correction. Full parity with pub5 head `beb242470c82327376a61d822cea1692443953d8` is not established: 109 MASTER paths changed since that baseline and require capability-by-capability reconciliation with the rewritten runtime. The original pub5 cross-repository ancestry has not been imported. The complete runtime and domain integration suites have not been executed. Do not delete pub5 or claim full operational acceptance. No production deployment is authorized by this import.
