const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const {
  hashPin,
  gerarPinSaltHex,
  hashAccessToken,
  safeEqualHex,
} = require("../lib/services/psico_pin_security");

describe("psico_pin_security", () => {
  it("hashPin é determinístico com mesmo salt", () => {
    const salt = gerarPinSaltHex();
    const a = hashPin("123456", salt);
    const b = hashPin("123456", salt);
    assert.equal(a, b);
    assert.equal(a.length, 64);
  });

  it("safeEqualHex compara hashes", () => {
    const salt = gerarPinSaltHex();
    const h = hashPin("999999", salt);
    assert.equal(safeEqualHex(h, h), true);
    assert.equal(safeEqualHex(h, hashPin("000000", salt)), false);
  });

  it("hashAccessToken não expõe token em claro", () => {
    const t = "abc123secret";
    const h = hashAccessToken(t);
    assert.notEqual(h, t);
    assert.equal(h.length, 64);
  });
});
