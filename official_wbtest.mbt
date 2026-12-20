// Data adapted from wamp-proto 6b39f053, testsuite/singlemessage/basic.
// Copyright typedef int GmbH and contributors. Vector data CC BY-SA 3.0
// https://creativecommons.org/licenses/by-sa/3.0/ . Original test harness Apache-2.0.
// Each test name gives the source file stem and 1-based sample index.

///|
fn accepted(text : String) -> Message raise {
  let msg = decode(text)
  let encoded = msg.encode()
  assert_true(decode(encoded) == msg)
  assert_true(@json.parse(encoded) == @json.parse(text))
  msg
}

///|
fn violation(text : String, field : String) -> Unit raise {
  let result = Ok(decode(text)) catch { e => Err(e) }
  match result {
    Err(ProtocolViolation(detail)) => assert_true(detail.contains(field))
    Ok(_) => fail("expected protocol_violation")
  }
}

///|
test "official abort #1" {
  let expected : Message = Abort({}, "wamp.error.system_shutdown", Absent)
  let wires : Array[String] = [
    "[3, {}, \"wamp.error.system_shutdown\"]", "[3,{},\"wamp.error.system_shutdown\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official authenticate #1" {
  let expected : Message = Authenticate(
    "gir1mSx+deCDUV7FgLvsQNTi6n3W/Z/WcZ/OT9RwdZY=",
    {},
  )
  let wires : Array[String] = [
    "[5, \"gir1mSx+deCDUV7FgLvsQNTi6n3W/Z/WcZ/OT9RwdZY=\", {}]", "[5,\"gir1mSx+deCDUV7FgLvsQNTi6n3W/Z/WcZ/OT9RwdZY=\",{}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official call #1" {
  let expected : Message = Call(
    7814135,
    {},
    "com.myapp.myprocedure1",
    Args(["Hello, world!"]),
  )
  let wires : Array[String] = [
    "[48, 7814135, {}, \"com.myapp.myprocedure1\", [\"Hello, world!\"]]", "[48,7814135,{},\"com.myapp.myprocedure1\",[\"Hello, world!\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official challenge #1" {
  let expected : Message = Challenge("wampcra", {})
  let wires : Array[String] = ["[4, \"wampcra\", {}]", "[4,\"wampcra\",{}]"]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official error #1" {
  let expected : Message = ErrorReply(
    48,
    7814135,
    {},
    "com.myapp.error",
    Absent,
  )
  let wires : Array[String] = [
    "[8, 48, 7814135, {}, \"com.myapp.error\"]", "[8,48,7814135,{},\"com.myapp.error\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official event #1" {
  let expected : Message = Event(
    9823526,
    112233445566,
    {},
    Args(["Hello, event!"]),
  )
  let wires : Array[String] = [
    "[36,9823526,112233445566,{},[\"Hello, event!\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official event #2" {
  let expected : Message = Event(
    5647382910,
    998877665544,
    { "enc_algo": "cryptobox", "enc_serializer": "msgpack" },
    Opaque("\u{0}g6Vjb2xvcqRibHVlpHNpemWlbGFyZ2WlY291bnQe"),
  )
  let wires : Array[String] = [
    "[36,5647382910,998877665544,{\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"msgpack\"},\"\\u0000g6Vjb2xvcqRibHVlpHNpemWlbGFyZ2WlY291bnQe\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
  guard accepted(wires[0]) is Event(_, _, _, payload) else { fail("payload") }
  assert_eq(
    @hex.encode(payload.bytes()),
    "83a5636f6c6f72a4626c7565a473697a65a56c61726765a5636f756e741e",
  )
}

///|
test "official event #3" {
  let expected : Message = Event(
    7418529630,
    556677889900,
    {
      "forward_for": [
        { "session": 2468013579, "authid": "frontend1", "authrole": "user" },
      ],
    },
    Args([100, "data"]),
  )
  let wires : Array[String] = [
    "[36,7418529630,556677889900,{\"forward_for\":[{\"session\":2468013579,\"authid\":\"frontend1\",\"authrole\":\"user\"}]},[100,\"data\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official event #4" {
  let expected : Message = Event(
    1357924680,
    987654321098,
    {
      "forward_for": [
        { "session": 3692581470, "authid": "router2", "authrole": "router" },
      ],
      "enc_algo": "cryptobox",
      "enc_serializer": "cbor",
    },
    Opaque("\u{0}omZzdGF0dXNpZm9yd2FyZGVkZGhvcHMC"),
  )
  let wires : Array[String] = [
    "[36,1357924680,987654321098,{\"forward_for\":[{\"session\":3692581470,\"authid\":\"router2\",\"authrole\":\"router\"}],\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"cbor\"},\"\\u0000omZzdGF0dXNpZm9yd2FyZGVkZGhvcHMC\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
  guard accepted(wires[0]) is Event(_, _, _, payload) else { fail("payload") }
  assert_eq(
    @hex.encode(payload.bytes()),
    "a26673746174757369666f7277617264656464686f707302",
  )
}

///|
test "official event #5" {
  ignore(accepted("[36,123,456,{\"publisher\":789},[\"args\"]]"))
}

///|
test "official event #6" {
  violation("[36,123,456,{\"publisher\":\"hello\"},[\"args\"]]", "publisher")
}

///|
test "official event #7" {
  ignore(accepted("[36,123,456,{\"publisher_authid\":\"alice\"},[\"args\"]]"))
}

///|
test "official event #8" {
  violation(
    "[36,123,456,{\"publisher_authid\":123},[\"args\"]]", "publisher_authid",
  )
}

///|
test "official event #9" {
  ignore(
    accepted("[36,123,456,{\"publisher_authrole\":\"manager\"},[\"args\"]]"),
  )
}

///|
test "official event #10" {
  violation(
    "[36,123,456,{\"publisher_authrole\":123},[\"args\"]]", "publisher_authrole",
  )
}

///|
test "official event #11" {
  ignore(accepted("[36,123,456,{\"topic\":\"com.example.topic\"},[\"args\"]]"))
}

///|
test "official event #12" {
  violation("[36,123,456,{\"topic\":123},[\"args\"]]", "topic")
}

///|
test "official event #13" {
  ignore(accepted("[36,123,456,{\"retained\":true},[\"args\"]]"))
}

///|
test "official event #14" {
  ignore(accepted("[36,123,456,{\"retained\":false},[\"args\"]]"))
}

///|
test "official event #15" {
  violation("[36,123,456,{\"retained\":\"hello\"},[\"args\"]]", "retained")
}

///|
test "official event #16" {
  ignore(accepted("[36,123,456,{\"transaction_hash\":\"abc123\"},[\"args\"]]"))
}

///|
test "official event #17" {
  violation(
    "[36,123,456,{\"transaction_hash\":123},[\"args\"]]", "transaction_hash",
  )
}

///|
test "official event #18" {
  ignore(accepted("[36,123,456,{\"x_acknowledged_delivery\":true},[\"args\"]]"))
}

///|
test "official event #19" {
  violation(
    "[36,123,456,{\"x_acknowledged_delivery\":\"hello\"},[\"args\"]]", "x_acknowledged_delivery",
  )
}

///|
test "official event #20" {
  ignore(accepted("[36,123,456,{\"forward_for\":[]},[\"args\"]]"))
}

///|
test "official event #21" {
  ignore(
    accepted(
      "[36,123,456,{\"forward_for\":[{\"session\":789,\"authid\":\"router1\",\"authrole\":\"router\"}]},[\"args\"]]",
    ),
  )
}

///|
test "official event #22" {
  violation(
    "[36,123,456,{\"forward_for\":\"hello\"},[\"args\"]]", "forward_for",
  )
}

///|
test "official event #23" {
  ignore(
    accepted("[36,123,456,{\"enc_algo\":\"cryptobox\"},\"a1666e6f74696365\"]"),
  )
}

///|
test "official event #24" {
  violation(
    "[36,123,456,{\"enc_algo\":\"invalid\"},\"a1666e6f74696365\"]", "enc_algo",
  )
}

///|
test "official event #25" {
  ignore(
    accepted(
      "[36,123,456,{\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"cbor\"},\"a1666e6f74696365\"]",
    ),
  )
}

///|
test "official goodbye #1" {
  let expected : Message = Goodbye({}, "wamp.close.normal")
  let wires : Array[String] = [
    "[6, {}, \"wamp.close.normal\"]", "[6,{},\"wamp.close.normal\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official hello #1" {
  let expected : Message = Hello("com.example.realm", {
    "roles": { "subscriber": {}, "publisher": {} },
  })
  let wires : Array[String] = [
    "[1, \"com.example.realm\", {\"roles\": {\"subscriber\": {}, \"publisher\": {}}}]",
    "[1,\"com.example.realm\",{\"roles\":{\"subscriber\":{},\"publisher\":{}}}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official invocation #1" {
  let expected : Message = Invocation(6131533, 9823526, {}, Absent)
  let wires : Array[String] = [
    "[68, 6131533, 9823526, {}]", "[68,6131533,9823526,{}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #1" {
  let expected : Message = Publish(
    239714735,
    {},
    "com.myapp.mytopic1",
    Args(["Hello, world!"]),
  )
  let wires : Array[String] = [
    "[16, 239714735, {}, \"com.myapp.mytopic1\", [\"Hello, world!\"]]", "[16,239714735,{},\"com.myapp.mytopic1\",[\"Hello, world!\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #2" {
  let expected : Message = Publish(
    123456789,
    { "enc_algo": "cryptobox", "enc_serializer": "msgpack" },
    "com.myapp.encrypted",
    Opaque("\u{0}gqVjb2xvcqZvcmFuZ2Wlc2l6ZXOTFwAqBw=="),
  )
  let wires : Array[String] = [
    "[16,123456789,{\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"msgpack\"},\"com.myapp.encrypted\",\"\\u0000gqVjb2xvcqZvcmFuZ2Wlc2l6ZXOTFwAqBw==\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
  guard accepted(wires[0]) is Publish(_, _, _, payload) else { fail("payload") }
  assert_eq(
    @hex.encode(payload.bytes()),
    "82a5636f6c6f72a66f72616e6765a573697a65739317002a07",
  )
}

///|
test "official publish #3" {
  let expected : Message = Publish(
    987654321,
    {
      "forward_for": [
        { "session": 3456789012, "authid": "client1", "authrole": "frontend" },
      ],
    },
    "com.myapp.topic2",
    Args([42, "test"]),
  )
  let wires : Array[String] = [
    "[16,987654321,{\"forward_for\":[{\"session\":3456789012,\"authid\":\"client1\",\"authrole\":\"frontend\"}]},\"com.myapp.topic2\",[42,\"test\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #4" {
  let expected : Message = Publish(
    555666777,
    {
      "enc_algo": "cryptobox",
      "enc_serializer": "cbor",
      "forward_for": [
        { "session": 8901234567, "authid": "router1", "authrole": "router" },
      ],
    },
    "com.myapp.secure",
    Opaque("\u{0}oWZub3RpY2Vxcm91dGVyMSBmb3J3YXJkZWQ="),
  )
  let wires : Array[String] = [
    "[16,555666777,{\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"cbor\",\"forward_for\":[{\"session\":8901234567,\"authid\":\"router1\",\"authrole\":\"router\"}]},\"com.myapp.secure\",\"\\u0000oWZub3RpY2Vxcm91dGVyMSBmb3J3YXJkZWQ=\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
  guard accepted(wires[0]) is Publish(_, _, _, payload) else { fail("payload") }
  assert_eq(
    @hex.encode(payload.bytes()),
    "a1666e6f7469636571726f757465723120666f72776172646564",
  )
}

///|
test "official publish #5" {
  let expected : Message = Publish(987654321, {}, "com.myapp.signal", Absent)
  let wires : Array[String] = ["[16,987654321,{},\"com.myapp.signal\"]"]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #6" {
  let expected : Message = Publish(
    111222333,
    {},
    "com.myapp.data",
    Keywords(["Alice", 30], { "role": "admin", "active": true }),
  )
  let wires : Array[String] = [
    "[16,111222333,{},\"com.myapp.data\",[\"Alice\",30],{\"role\":\"admin\",\"active\":true}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #7" {
  let expected : Message = Publish(
    444555666,
    { "acknowledge": true },
    "com.myapp.important",
    Keywords([100, "critical"], { "priority": "high", "count": 5 }),
  )
  let wires : Array[String] = [
    "[16,444555666,{\"acknowledge\":true},\"com.myapp.important\",[100,\"critical\"],{\"priority\":\"high\",\"count\":5}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official publish #8" {
  ignore(accepted("[16,123,{\"acknowledge\":true},\"com.example.topic\"]"))
}

///|
test "official publish #9" {
  ignore(accepted("[16,123,{\"acknowledge\":false},\"com.example.topic\"]"))
}

///|
test "official publish #10" {
  violation(
    "[16,123,{\"acknowledge\":\"hello\"},\"com.example.topic\"]", "acknowledge",
  )
}

///|
test "official publish #11" {
  violation("[16,123,{\"acknowledge\":1},\"com.example.topic\"]", "acknowledge")
}

///|
test "official publish #12" {
  ignore(accepted("[16,123,{\"exclude_me\":true},\"com.example.topic\"]"))
}

///|
test "official publish #13" {
  ignore(accepted("[16,123,{\"exclude_me\":false},\"com.example.topic\"]"))
}

///|
test "official publish #14" {
  violation(
    "[16,123,{\"exclude_me\":\"hello\"},\"com.example.topic\"]", "exclude_me",
  )
}

///|
test "official publish #15" {
  ignore(accepted("[16,123,{\"exclude\":[]},\"com.example.topic\"]"))
}

///|
test "official publish #16" {
  ignore(accepted("[16,123,{\"exclude\":[123,456,789]},\"com.example.topic\"]"))
}

///|
test "official publish #17" {
  violation("[16,123,{\"exclude\":\"hello\"},\"com.example.topic\"]", "exclude")
}

///|
test "official publish #18" {
  violation(
    "[16,123,{\"exclude\":[\"hello\"]},\"com.example.topic\"]", "exclude",
  )
}

///|
test "official publish #19" {
  ignore(accepted("[16,123,{\"exclude_authid\":[]},\"com.example.topic\"]"))
}

///|
test "official publish #20" {
  ignore(
    accepted(
      "[16,123,{\"exclude_authid\":[\"alice\",\"bob\"]},\"com.example.topic\"]",
    ),
  )
}

///|
test "official publish #21" {
  violation(
    "[16,123,{\"exclude_authid\":\"hello\"},\"com.example.topic\"]", "exclude_authid",
  )
}

///|
test "official publish #22" {
  violation(
    "[16,123,{\"exclude_authid\":[123]},\"com.example.topic\"]", "exclude_authid",
  )
}

///|
test "official publish #23" {
  ignore(
    accepted(
      "[16,123,{\"exclude_authrole\":[\"manager\",\"staff\"]},\"com.example.topic\"]",
    ),
  )
}

///|
test "official publish #24" {
  violation(
    "[16,123,{\"exclude_authrole\":\"manager\"},\"com.example.topic\"]", "exclude_authrole",
  )
}

///|
test "official publish #25" {
  ignore(accepted("[16,123,{\"eligible\":[]},\"com.example.topic\"]"))
}

///|
test "official publish #26" {
  ignore(accepted("[16,123,{\"eligible\":[123,456]},\"com.example.topic\"]"))
}

///|
test "official publish #27" {
  violation(
    "[16,123,{\"eligible\":\"hello\"},\"com.example.topic\"]", "eligible",
  )
}

///|
test "official publish #28" {
  ignore(
    accepted("[16,123,{\"eligible_authid\":[\"alice\"]},\"com.example.topic\"]"),
  )
}

///|
test "official publish #29" {
  violation(
    "[16,123,{\"eligible_authid\":123},\"com.example.topic\"]", "eligible_authid",
  )
}

///|
test "official publish #30" {
  ignore(
    accepted(
      "[16,123,{\"eligible_authrole\":[\"manager\"]},\"com.example.topic\"]",
    ),
  )
}

///|
test "official publish #31" {
  violation(
    "[16,123,{\"eligible_authrole\":[123]},\"com.example.topic\"]", "eligible_authrole",
  )
}

///|
test "official publish #32" {
  ignore(accepted("[16,123,{\"retain\":true},\"com.example.topic\"]"))
}

///|
test "official publish #33" {
  ignore(accepted("[16,123,{\"retain\":false},\"com.example.topic\"]"))
}

///|
test "official publish #34" {
  violation("[16,123,{\"retain\":\"hello\"},\"com.example.topic\"]", "retain")
}

///|
test "official publish #35" {
  ignore(
    accepted("[16,123,{\"transaction_hash\":\"abc123\"},\"com.example.topic\"]"),
  )
}

///|
test "official publish #36" {
  violation(
    "[16,123,{\"transaction_hash\":123},\"com.example.topic\"]", "transaction_hash",
  )
}

///|
test "official publish #37" {
  ignore(accepted("[16,123,{\"forward_for\":[]},\"com.example.topic\"]"))
}

///|
test "official publish #38" {
  ignore(
    accepted(
      "[16,123,{\"forward_for\":[{\"session\":123,\"authid\":\"router1\",\"authrole\":\"router\"}]},\"com.example.topic\"]",
    ),
  )
}

///|
test "official publish #39" {
  violation(
    "[16,123,{\"forward_for\":\"hello\"},\"com.example.topic\"]", "forward_for",
  )
}

///|
test "official publish #40" {
  ignore(
    accepted(
      "[16,123,{\"enc_algo\":\"cryptobox\"},\"com.example.topic\",\"a1666e6f74696365\"]",
    ),
  )
}

///|
test "official publish #41" {
  violation(
    "[16,123,{\"enc_algo\":\"invalid\"},\"com.example.topic\",\"a1666e6f74696365\"]",
    "enc_algo",
  )
}

///|
test "official publish #42" {
  ignore(
    accepted(
      "[16,123,{\"enc_algo\":\"cryptobox\",\"enc_serializer\":\"cbor\"},\"com.example.topic\",\"a1666e6f74696365\"]",
    ),
  )
}

///|
test "official published #1" {
  let expected : Message = Published(239714735, 4429313566)
  let wires : Array[String] = [
    "[17, 239714735, 4429313566]", "[17,239714735,4429313566]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official register #1" {
  let expected : Message = Register(25349185, {}, "com.myapp.myprocedure1")
  let wires : Array[String] = [
    "[64, 25349185, {}, \"com.myapp.myprocedure1\"]", "[64,25349185,{},\"com.myapp.myprocedure1\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official registered #1" {
  let expected : Message = Registered(25349185, 2103333224)
  let wires : Array[String] = [
    "[65, 25349185, 2103333224]", "[65,25349185,2103333224]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official result #1" {
  let expected : Message = ResultReply(7814135, {}, Args(["Hello, world!"]))
  let wires : Array[String] = [
    "[50, 7814135, {}, [\"Hello, world!\"]]", "[50,7814135,{},[\"Hello, world!\"]]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official subscribe #1" {
  let expected : Message = Subscribe(713845233, {}, "com.myapp.mytopic1")
  let wires : Array[String] = [
    "[32, 713845233, {}, \"com.myapp.mytopic1\"]", "[32,713845233,{},\"com.myapp.mytopic1\"]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official subscribe #2" {
  ignore(accepted("[32,123,{\"match\":\"exact\"},\"com.example.topic\"]"))
}

///|
test "official subscribe #3" {
  ignore(accepted("[32,123,{\"match\":\"prefix\"},\"com.example.topic\"]"))
}

///|
test "official subscribe #4" {
  ignore(accepted("[32,123,{\"match\":\"wildcard\"},\"com.example.topic\"]"))
}

///|
test "official subscribe #5" {
  violation("[32,123,{\"match\":\"invalid\"},\"com.example.topic\"]", "match")
}

///|
test "official subscribe #6" {
  violation("[32,123,{\"match\":123},\"com.example.topic\"]", "match")
}

///|
test "official subscribe #7" {
  ignore(accepted("[32,123,{\"get_retained\":true},\"com.example.topic\"]"))
}

///|
test "official subscribe #8" {
  ignore(accepted("[32,123,{\"get_retained\":false},\"com.example.topic\"]"))
}

///|
test "official subscribe #9" {
  violation(
    "[32,123,{\"get_retained\":\"hello\"},\"com.example.topic\"]", "get_retained",
  )
}

///|
test "official subscribe #10" {
  ignore(accepted("[32,123,{\"forward_for\":[]},\"com.example.topic\"]"))
}

///|
test "official subscribe #11" {
  ignore(
    accepted(
      "[32,123,{\"forward_for\":[{\"session\":123,\"authid\":\"router1\",\"authrole\":\"router\"}]},\"com.example.topic\"]",
    ),
  )
}

///|
test "official subscribe #12" {
  violation(
    "[32,123,{\"forward_for\":\"hello\"},\"com.example.topic\"]", "forward_for",
  )
}

///|
test "official subscribed #1" {
  let expected : Message = Subscribed(713845233, 5512315355)
  let wires : Array[String] = [
    "[33, 713845233, 5512315355]", "[33,713845233,5512315355]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official unregister #1" {
  let expected : Message = Unregister(788923562, 2103333224)
  let wires : Array[String] = [
    "[66, 788923562, 2103333224]", "[66,788923562,2103333224]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official unregistered #1" {
  let expected : Message = Unregistered(788923562)
  let wires : Array[String] = ["[67, 788923562]", "[67,788923562]"]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official unsubscribe #1" {
  let expected : Message = Unsubscribe(85346237, 5512315355)
  let wires : Array[String] = [
    "[34, 85346237, 5512315355]", "[34,85346237,5512315355]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official unsubscribed #1" {
  let expected : Message = Unsubscribed(85346237)
  let wires : Array[String] = ["[35, 85346237]", "[35,85346237]"]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official welcome #1" {
  let expected : Message = Welcome(9129137332, {
    "roles": { "broker": {}, "dealer": {} },
  })
  let wires : Array[String] = [
    "[2, 9129137332, {\"roles\": {\"broker\": {}, \"dealer\": {}}}]", "[2,9129137332,{\"roles\":{\"broker\":{},\"dealer\":{}}}]",
  ]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}

///|
test "official yield #1" {
  let expected : Message = Yield(6131533, {}, Absent)
  let wires : Array[String] = ["[70, 6131533, {}]", "[70,6131533,{}]"]
  for wire in wires {
    let parsed = accepted(wire)
    assert_true(parsed == expected)
    assert_true(wires.contains(parsed.encode()))
  }
  assert_true(wires.contains(expected.encode()))
}
