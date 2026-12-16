# Report a security issue

For a suspected issue with signing, vault confidentiality, file access, agent routing or the gateway, email [Supersonic Labs](mailto:hello@supersoniclabs.ai?subject=Origon%20security%20report) with the subject **Origon security report**. Use this first message to request a private follow-up channel for sensitive material.

Include the version or commit, operating system, affected component, expected behavior and a minimal reproduction using fictional data. Keep sensitive details out of public issues and pull requests. Never send real signing keys, passwords, vault backups, tokens or private chat exports.

We review reports against the current main branch. Older development builds may lack fixes. There is no supported hosted gateway in this repository.

## Trust boundaries

- A valid record identifies a key. Verify the expected public key independently. A signature does not establish who controlled that key.
- Treat public content, imported records and agent output as untrusted. A similarity result is a lead.
- Test with disposable local folders. Git hooks and agent processes run with the permissions of the current user.
- Read [the data flow and evidence limits](Traceability.md) before sharing records. If a real secret is exposed, revoke it with its issuer.
