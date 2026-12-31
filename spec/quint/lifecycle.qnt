module lifecycle {
  pure val DEVICES = Set(1, 2)
  pure val USERS = Set(1, 2)
  pure val EMAILS = Set(1, 2)
  pure val DROPS = Set(1, 2, 3)
  pure val CODES = Set(0, 1, 2)
  pure val HOUR = 3600
  pure val DAY = 24 * HOUR
  pure val CONFIRMATION_TTL = 7 * DAY
  pure val RESEND_WAIT = HOUR

  type Subscription = {
    status: str, sentAt: int, previousSentAt: int, confirmedAt: int,
    confirmToken: bool, unsubscribeToken: bool
  }
  type Drop = { author: int, lastEditor: int, code: int, screenshot: str }
  type State = {
    now: int, users: Set[int], sessions: int -> int,
    subscriptions: int -> Subscription, drops: int -> Drop
  }

  pure val noSubscription: Subscription = {
    status: "none", sentAt: -1, previousSentAt: -1, confirmedAt: -1,
    confirmToken: false, unsubscribeToken: false
  }
  pure val noDrop: Drop = { author: 0, lastEditor: 0, code: 0, screenshot: "skipped" }

  var state: State

  action init = state' = {
    now: 0, users: Set(), sessions: DEVICES.mapBy(_ => 0),
    subscriptions: EMAILS.mapBy(_ => noSubscription), drops: DROPS.mapBy(_ => noDrop)
  }

  action login(device: int, user: int): bool =
    state' = { ...state, users: state.users.union(Set(user)), sessions: state.sessions.set(device, user) }

  action logout(device: int): bool =
    state' = { ...state, sessions: state.sessions.set(device, 0) }

  action subscribe(email: int): bool = {
    val old = state.subscriptions.get(email)
    val sends = old.status != "active" and (old.sentAt < 0 or state.now - old.sentAt >= RESEND_WAIT)
    val pending = {
      status: "pending", sentAt: state.now, previousSentAt: old.sentAt, confirmedAt: -1,
      confirmToken: true, unsubscribeToken: true
    }
    state' = { ...state, subscriptions: state.subscriptions.set(email, if (sends) pending else old) }
  }

  action confirm(email: int): bool = {
    val old = state.subscriptions.get(email)
    all {
      old.confirmToken,
      state.now <= old.sentAt + CONFIRMATION_TTL,
      state' = { ...state, subscriptions: state.subscriptions.set(email,
        { ...old, status: "active", confirmedAt: state.now, confirmToken: false }) },
    }
  }

  action unsubscribe(email: int): bool = {
    val old = state.subscriptions.get(email)
    all {
      old.unsubscribeToken,
      state' = { ...state, subscriptions: state.subscriptions.set(email,
        { ...old, status: "unsubscribed", confirmToken: false, unsubscribeToken: false }) },
    }
  }

  pure def screenshotFor(code: int): str = if (code == 0) "skipped" else "pending"

  action publish(device: int, drop: int, code: int): bool = {
    val user = state.sessions.get(device)
    all {
      user != 0,
      state.drops.get(drop).author == 0,
      state' = { ...state, drops: state.drops.set(drop,
        { author: user, lastEditor: user, code: code, screenshot: screenshotFor(code) }) },
    }
  }

  action edit(device: int, drop: int, code: int): bool = {
    val user = state.sessions.get(device)
    val old = state.drops.get(drop)
    all {
      user != 0,
      old.author == user,
      state' = { ...state, drops: state.drops.set(drop, { ...old, lastEditor: user, code: code,
        screenshot: if (code == old.code) old.screenshot else screenshotFor(code) }) },
    }
  }

  action finishScreenshot(drop: int, result: str): bool = {
    val old = state.drops.get(drop)
    all {
      old.screenshot.in(Set("pending", "failed")),
      state' = { ...state, drops: state.drops.set(drop, { ...old, screenshot: result }) },
    }
  }

  action completeScreenshot(drop: int): bool = finishScreenshot(drop, "completed")

  action failScreenshot(drop: int): bool = finishScreenshot(drop, "failed")

  action tick(seconds: int): bool = state' = { ...state, now: state.now + seconds }

  action step = {
    nondet device = DEVICES.oneOf()
    nondet user = USERS.oneOf()
    nondet email = EMAILS.oneOf()
    nondet drop = DROPS.oneOf()
    nondet code = CODES.oneOf()
    nondet seconds = Set(60, HOUR, DAY, CONFIRMATION_TTL).oneOf()
    any {
      login(device, user),
      logout(device),
      subscribe(email),
      confirm(email),
      unsubscribe(email),
      publish(device, drop, code),
      edit(device, drop, code),
      completeScreenshot(drop),
      failScreenshot(drop),
      tick(seconds),
    }
  }

  val sessionsBelongToUsers =
    DEVICES.forall(device => state.sessions.get(device) == 0 or state.sessions.get(device).in(state.users))

  val knownSubscriptionStatuses =
    EMAILS.forall(email => state.subscriptions.get(email).status.in(Set("none", "pending", "active", "unsubscribed")))

  val tokensMatchStatus = EMAILS.forall(email => {
    val subscription = state.subscriptions.get(email)
    and {
      subscription.confirmToken iff subscription.status == "pending",
      subscription.unsubscribeToken iff subscription.status.in(Set("pending", "active")),
    }
  })

  val confirmedBeforeExpiry = EMAILS.forall(email => {
    val subscription = state.subscriptions.get(email)
    subscription.status == "active" implies and {
      subscription.confirmedAt >= subscription.sentAt,
      subscription.confirmedAt <= subscription.sentAt + CONFIRMATION_TTL,
    }
  })

  val resendsAreSpaced = EMAILS.forall(email => {
    val subscription = state.subscriptions.get(email)
    subscription.previousSentAt >= 0 implies subscription.sentAt - subscription.previousSentAt >= RESEND_WAIT
  })

  val dropsBelongToUsers =
    DROPS.forall(drop => state.drops.get(drop).author == 0 or state.drops.get(drop).author.in(state.users))

  val onlyAuthorsEdit =
    DROPS.forall(drop => state.drops.get(drop).lastEditor == state.drops.get(drop).author)

  val screenshotsMatchCode = DROPS.forall(drop => {
    val row = state.drops.get(drop)
    and {
      row.screenshot.in(Set("skipped", "pending", "completed", "failed")),
      row.code == 0 iff row.screenshot == "skipped",
    }
  })

  val inv = and {
    sessionsBelongToUsers,
    knownSubscriptionStatuses,
    tokensMatchStatus,
    confirmedBeforeExpiry,
    resendsAreSpaced,
    dropsBelongToUsers,
    onlyAuthorsEdit,
    screenshotsMatchCode,
  }

  run sessionTest = init
    .then(login(1, 1))
    .expect(state.sessions.get(1) == 1)
    .then(logout(1))
    .expect(state.sessions.get(1) == 0)
    .then(publish(1, 1, 0).fail())

  run subscriptionTest = init
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).status == "pending")
    .then(confirm(1))
    .expect(state.subscriptions.get(1).status == "active")
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).status == "active")
    .then(unsubscribe(1))
    .expect(state.subscriptions.get(1).status == "unsubscribed")
    .then(confirm(1).fail())

  run confirmationExpiryTest = init
    .then(subscribe(1))
    .then(tick(CONFIRMATION_TTL))
    .then(confirm(1))
    .expect(state.subscriptions.get(1).status == "active")
    .then(subscribe(2))
    .then(tick(CONFIRMATION_TTL + 1))
    .then(confirm(2).fail())

  run resendWaitTest = init
    .then(subscribe(1))
    .then(tick(RESEND_WAIT - 1))
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).sentAt == 0)
    .then(tick(1))
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).sentAt == RESEND_WAIT)
    .then(unsubscribe(1))
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).status == "unsubscribed")
    .then(tick(RESEND_WAIT))
    .then(subscribe(1))
    .expect(state.subscriptions.get(1).status == "pending")

  run authorOnlyEditTest = init
    .then(login(1, 1))
    .then(login(2, 2))
    .then(publish(1, 1, 0))
    .expect(state.drops.get(1).screenshot == "skipped")
    .then(edit(2, 1, 1).fail())

  run screenshotRetryTest = init
    .then(login(1, 1))
    .then(publish(1, 1, 1))
    .expect(state.drops.get(1).screenshot == "pending")
    .then(failScreenshot(1))
    .expect(state.drops.get(1).screenshot == "failed")
    .then(edit(1, 1, 1))
    .expect(state.drops.get(1).screenshot == "failed")
    .then(completeScreenshot(1))
    .expect(state.drops.get(1).screenshot == "completed")
    .then(edit(1, 1, 2))
    .expect(state.drops.get(1).screenshot == "pending")
    .then(edit(1, 1, 0))
    .expect(state.drops.get(1).screenshot == "skipped")
}
