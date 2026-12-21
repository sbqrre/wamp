///|
test "all payload-bearing forms accept omission, empty lists, args, kwargs or both" {
  for
    head in [
      "[3,{},\"app.err\"", "[8,48,1,{},\"app.err\"", "[16,1,{},\"t\"", "[36,1,1,{}",
      "[48,1,{},\"p\"", "[50,1,{}", "[68,1,2,{}", "[70,1,{}",
    ] {
    for
      suffix in [
        "]", ",[]]", ",[null,false,1.25]]", ",[],{}]", ",[1],{\"k\":2}]", ",[],{\"k\":2}]",
      ] {
      let frame = head + suffix
      assert_eq(decode(frame).encode(), frame)
    }
    for bad in [",{}]", ",null]", ",\"args\"]", ",[],[]]", ",[],{},0]"] {
      violation(head + bad, "arguments")
    }
  }
}

///|
test "loose Unicode components, stricter recommendations and the reserved namespace" {
  for s in ["A", "a.b-c", "例.子", "wampish.client"] {
    assert_true(valid_uri(s))
    ignore(Message::Subscribe(1, {}, s).encode())
  }
  assert_true(!valid_uri("A-b", strict=true))
  assert_true(valid_uri("_a.9", strict=true))
  for
    s in [
      "", ".a", "a.", "a..b", "a#", "a b", "\t", "\n", "a\u{a0}b", "a\u{3000}b",
    ] {
    assert_true(!valid_uri(s))
  }
  violation("[48,1,{},\"wamp.fn\"]", "uri")
  ignore(decode("[8,48,1,{},\"wamp.error.no_such_procedure\"]"))
}

///|
test "identifier lexemes survive double rounding at the upper bound" {
  for
    raw in [
      "0", "-1", "1.0", "1.5", "1e0", "9007199254740993", "9007199254740994", "9007199254740992.1",
      "true", "null", "\"1\"",
    ] {
    violation("[17,1," + raw + "]", "id")
    violation("[16,1,{\"eligible\":[" + raw + "]},\"t\"]", "eligible")
  }
  assert_eq(
    decode("[17,9007199254740992,1]").encode(),
    "[17,9007199254740992,1]",
  )
  assert_eq(next_id(MAX_ID), 1L)
  violation("[1.0,\"lab\",{\"roles\":{\"caller\":{}}}]", "id")
}

///|
test "booleans, duplicate keys, unknown extensions, message length and error origin" {
  for raw in ["0", "1", "\"true\"", "null", "[]", "{}"] {
    violation("[16,1,{\"acknowledge\":" + raw + "},\"t\"]", "acknowledge")
    violation("[36,1,1,{\"retained\":" + raw + "}]", "retained")
  }
  violation("[16,1,{\"acknowledge\":false,\"acknowledge\":true},\"t\"]", "JSON")
  ignore(decode("[32,1,{\"custom_key\":{\"a\":null}},\"a\"]"))
  ignore(decode("[36,1,2,{\"_future\":0}]"))
  for
    text in [
      "[]", "{}", "[999]", "[17,1]", "[17,1,2,3]", "[33,1,false]", "[48,1,[],\"p\"]",
      "[8,17,1,{},\"app.fail\"]", "[6,{},\"a\",[]]", "[1,\"a\",{\"roles\":{\"broker\":{}}}]",
      "[2,1,{}]",
    ] {
    violation(text, "")
  }
}

///|
test "binary application arguments and invalid base64" {
  let bytes = b"\x00\xffabc"
  let m : Message = Call(1, {}, "p", Args([binary(bytes)]))
  guard decode(m.encode()) is Call(_, _, _, Args([value])) else {
    fail("binary")
  }
  assert_eq(unbinary(value), bytes)
  violation("[36,1,1,{\"enc_algo\":\"cryptobox\"},\"\\u0000!bad\"]", "base64")
}

///|
fn connected() -> Client raise {
  let c = Client::new()
  ignore(c.join("lab"))
  let response = c.receive("[2,9,{\"roles\":{\"dealer\":{},\"broker\":{}}}]")
  assert_true(response.received is Some(Welcome(9, _)))
  c
}

///|
test "client does not consume IDs on local errors or expect replies to silent publishes" {
  let c = Client::new()
  try {
    ignore(c.request(Call("p", Absent)))
    fail("pre-session")
  } catch {
    ProtocolViolation(_) => ()
    e => raise e
  }
  ignore(c.join("lab"))
  ignore(c.receive("[2,9,{\"roles\":{\"broker\":{}}}]"))
  for req in [Request::Subscribe("bad..topic"), Call("p", Absent)] {
    let ok = try {
      ignore(c.request(req))
      true
    } catch {
      _ => false
    }
    assert_true(!ok)
  }
  assert_true(
    c.request(Publish("a", Absent, acknowledge=false)) ==
    Publish(1, {}, "a", Absent),
  )
  assert_true(c.pending.is_empty())
  assert_true(
    c.receive("[17,1,3]").reply == Some(abort_frame("protocol_violation")),
  )
  assert_true(c.phase() == Closed && c.session_id() == None)
}

///|
test "client rejects out-of-phase, duplicate or uncorrelated router frames" {
  for
    text in [
      "[2,1,{\"roles\":{\"broker\":{}}}]", "[50,1,{}]", "[36,1,1,{}]", "[68,2,1,{}]",
      "[4,\"auth\",{}]", "[1,\"lab\",{\"roles\":{\"caller\":{}}}]",
    ] {
    let c = connected()
    assert_true(
      c.receive(text).reply == Some(abort_frame("protocol_violation")),
    )
    assert_true(c.phase() == Closed)
    assert_true(c.receive(text).reply == None)
  }
  let c = Client::new()
  ignore(c.join("lab"))
  assert_true(c.receive("[6,{},\"app.bye\"]").reply is Some(Abort(_, _, _)))
}

///|
test "client tracks both directions across wrap, replies exactly once and releases state" {
  let c = connected()
  c.outgoing = MAX_ID
  c.incoming = MAX_ID
  ignore(c.request(Register("p")))
  ignore(c.receive("[65,9007199254740992,3]"))
  assert_true(c.procedure(3) == Some("p"))
  for id in [MAX_ID, 1L] {
    let frame = Message::Invocation(id, 3, {}, Absent).encode()
    assert_true(c.receive(frame).received is Some(Invocation(_, 3, _, _)))
    assert_true(
      c.respond(id, Absent, error_uri="app.bad") ==
      ErrorReply(68, id, {}, "app.bad", Absent),
    )
    let twice = try {
      ignore(c.respond(id, Absent))
      true
    } catch {
      _ => false
    }
    assert_true(!twice)
  }
  assert_true(c.request(Subscribe("t")) == Subscribe(1, {}, "t"))
  ignore(c.receive("[33,1,4]"))
  assert_true(c.topic(4) == Some("t"))
  assert_true(c.receive("[6,{},\"app.done\"]").reply == Some(farewell()))
  assert_true(c.procedure(3) == None && c.topic(4) == None)
}

///|
test "client shutdown discards late results and never echoes ABORT" {
  let c = connected()
  ignore(c.leave())
  assert_true(c.receive("[50,1,{}]").received == None && c.phase() == Closing)
  assert_true(
    c.receive("[6,{},\"app.done\"]").reply == None && c.phase() == Closed,
  )
  let d = connected()
  assert_true(
    d.receive("[3,{},\"app.offline\",[],{}]").reply == None &&
    d.phase() == Closed,
  )
}

///|
test "metadata keys have two namespaces, distinct from application kwargs" {
  for key in ["", "a", "xy", "_ab", "1key", "BAD-NAME", "x.y", "meta key"] {
    let opts = "{\"" + key + "\":true}"
    for
      frame in [
        "[32,1," + opts + ",\"topic\"]",
        "[8,48,1," + opts + ",\"app.fail\"]",
        "[6," + opts + ",\"app.done\"]",
      ] {
      violation(frame, "key")
    }
    let d : Dict = Map([])
    d[key] = true
    let m : Message = Subscribe(1, d, "topic")
    let allowed = try {
      ignore(m.encode())
      true
    } catch {
      _ => false
    }
    assert_true(!allowed)
  }
  ignore(
    accepted("[48,1,{\"abc\":0,\"_a09\":null},\"x\",[],{\"A-b\":1,\"\":true}]"),
  )
}

///|
test "WAMP JSON binary markers are not URIs or text metadata" {
  for
    frame in [
      "[32,1,{},\"\\u0000YQ==\"]", "[48,1,{},\"\\u0000!bad\"]", "[1,\"\\u0000YQ==\",{\"roles\":{\"caller\":{}}}]",
      "[8,48,1,{},\"\\u0000YQ==\"]", "[6,{\"message\":\"\\u0000YQ==\"},\"app.done\"]",
    ] {
    violation(frame, "")
  }
  ignore(accepted("[48,1,{},\"x\",[\"\\u0000YQ==\"]]"))
}
