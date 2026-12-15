# Origon credits · local pilot

Use Python 3.10+ in a private directory outside indexed projects. The database contains hashed bearer tokens, account balances and usage metadata. It does not store prompt or response text. The service still handles the plaintext request in memory. Keep the printed account token private.

```sh
python3 server.py create studio
python3 server.py grant studio 1000 invoice-001
python3 server.py serve
```

In the desktop client select **Origon credits**. Use `http://127.0.0.1:8771` and paste the token printed by create. The offline demo exercises the signature, transport and accounting code. Its reply, rates and usage are simulated. Run the grant command for each paid invoice after validating it outside this service. Identical invoices are idempotent. Credits carry over. There is no payment collection, entitlement renewal, tax calculation or automatic expiration.

Use `python3 server.py held` to investigate outstanding reservations. After reconciling against provider records, run `python3 server.py settle studio REQUEST_HASH ACTUAL_CREDITS` to close one. Use zero only for a confirmed refund. Lost responses cannot be replayed because text is not retained. Run `python3 -B -m unittest discover -s gateway` from the source root for offline tests.

## Bedrock adapter

External inference is off by default. A pilot operator needs a supported model that accepts both Converse and CountTokens, scoped AWS credentials on the gateway host, a current boto3 release and model access. Configure AWS_REGION, BEDROCK_MODEL, MAX_OUTPUT, INPUT_PER_1K and OUTPUT_PER_1K as explicit settings. The latter two values are integer Origon credits per thousand tokens. To opt into billable calls, both ORIGON_ALLOW_PAID_INFERENCE=yes and the serve flag --bedrock are required. Keep production and demo databases separate with the global --db option.

The gateway reserves a rounded-up price for estimated input plus maximum output. It settles against reported token counts. Explicit provider rejections release the hold. Ambiguous failures retain it for review. It does not account for provider extras, cache charges, tools or multiple modalities. The request ID is an idempotency key. The gateway does not act as an independent signature authority.

The server binds only to loopback. Before a public launch, add TLS termination, rate and capacity limits, token revocation, identity and access controls, independently verified billing webhooks, fraud handling, backups, retention policy, redacted observability and financial reconciliation. Review [AWS Customer Agreement](https://aws.amazon.com/agreement/) and [per-model access and license conditions](https://docs.aws.amazon.com/bedrock/latest/userguide/model-access.html). Treat raw provider-access resale as a separate commercial question requiring authorization. An internal credit measure does not resolve the contract. No production approval or deployment is implied.
