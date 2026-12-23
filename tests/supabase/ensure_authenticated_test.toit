// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the TESTS_LICENSE file.

import http
import net
import supabase
import expect show *

class FakeStorage implements supabase.LocalStorage:
  auth/any := null
  has-auth -> bool: return auth != null
  get-auth -> any?: return auth
  set-auth value/any -> none: auth = value
  remove-auth -> none: auth = null

// An expired session (expires_at is the epoch), so a refresh is triggered.
expired-session -> Map:
  return {
    "access_token": "old-access",
    "expires_at_epoch_ms": 0,
    "refresh_token": "the-refresh-token",
    "token_type": "bearer",
  }

main:
  network := net.open
  try:
    test-server-error network --status=401 --message="invalid refresh token" --expect-dropped
    test-server-error network --status=429 --message="too many requests" --no-expect-dropped
    test-server-error network --status=503 --message="unavailable" --no-expect-dropped
    test-network-error network
    test-corrupt-session network
  finally:
    network.close

/// Only a server that rejects the refresh token logs the user out.
test-server-error network/net.Interface --status/int --message/string --expect-dropped/bool:
  server := http.Server
  socket := network.tcp-listen 0
  port := socket.local-address.port
  task-handle := task --background::
    server.listen socket:: | request/http.RequestIncoming writer/http.ResponseWriter |
      // Drain the request body before responding.
      request.body.drain
      writer.headers.set "Content-Type" "application/json"
      writer.write-headers status
      writer.out.write """{"message": "$message"}"""
      writer.close
  try:
    storage := FakeStorage
    storage.auth = expired-session
    client := supabase.Client network
        --uri="http://localhost:$port"
        --anon="anon"
        --local-storage=storage
    called := false
    client.ensure-authenticated: | reason | called = true
    expect called
    expect-equals expect-dropped (not storage.has-auth)
    client.close
  finally:
    task-handle.cancel

/// A network error (nothing listening) keeps the session.
test-network-error network/net.Interface:
  socket := network.tcp-listen 0
  port := socket.local-address.port
  // Close immediately, so that connecting is refused.
  socket.close

  storage := FakeStorage
  storage.auth = expired-session
  client := supabase.Client network
      --uri="http://localhost:$port"
      --anon="anon"
      --local-storage=storage
  called := false
  client.ensure-authenticated: | reason | called = true
  expect called
  // The refresh failed because of a network error. The session must survive, so
  // that the user stays logged in once the device is back online.
  expect storage.has-auth
  expect-equals "the-refresh-token" storage.get-auth["refresh_token"]
  client.close

/// A corrupt stored session is dropped.
test-corrupt-session network/net.Interface:
  storage := FakeStorage
  storage.auth = {"garbage": true}
  client := supabase.Client network
      --uri="http://localhost:12345"
      --anon="anon"
      --local-storage=storage
  called := false
  client.ensure-authenticated: | reason | called = true
  expect called
  expect-not storage.has-auth
  client.close
