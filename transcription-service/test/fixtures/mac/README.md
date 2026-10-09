# TEST-ONLY certificate chain

Generated locally with `openssl` for `test/macIdentity.test.ts`. **Not Apple's, not secret, never
trusted outside tests.** The intermediate carries OID `1.2.840.113635.100.6.2.1` and the leaf
`1.2.840.113635.100.6.11.1`, the two extensions Apple's App Store Server Library requires, so the
library's real chain verification runs against `root.der` instead of being mocked. Only the leaf key is kept, to sign test transactions; the root and intermediate keys were deleted after generation. The production
root is `certs/AppleRootCA-G3.cer`, downloaded from apple.com (SHA-256 fingerprint
`63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79`).
