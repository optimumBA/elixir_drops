module weekly_digest {
  type Subscriber = str
  type Status = str
  type Week = int

  type Delivery = {
    recipient: Subscriber,
    recipientStatus: Status,
    recipientsCount: int,
    week: Week,
    unsubscribeOwner: Subscriber,
    wasEnabled: bool,
    dropsInWeek: int,
  }

  pure val SUBSCRIBERS: Set[Subscriber] = Set("alice@ex.com", "bob@ex.com", "carol@ex.com")
  pure val MAX_WEEK: int = 3

  var newsletterEnabled: bool
  var currentWeek: Week
  var recentDropsCount: int
  var statuses: Subscriber -> Status
  var delivered: Set[(Subscriber, Week)]
  var deliveries: List[Delivery]
  var sendCount: (Subscriber, Week) -> int

  pure val ALL_PAIRS: Set[(Subscriber, Week)] =
    tuples(SUBSCRIBERS, 1.to(MAX_WEEK))

  action init = {
    nondet en = oneOf(Set(true, false))
    nondet drops = oneOf(Set(0, 1, 2))
    nondet sAlice = oneOf(Set("active", "pending", "unsubscribed"))
    nondet sBob = oneOf(Set("active", "pending", "unsubscribed"))
    nondet sCarol = oneOf(Set("active", "pending", "unsubscribed"))
    all {
      newsletterEnabled' = en,
      currentWeek' = 1,
      recentDropsCount' = drops,
      statuses' = Map("alice@ex.com" -> sAlice, "bob@ex.com" -> sBob, "carol@ex.com" -> sCarol),
      delivered' = Set(),
      deliveries' = List(),
      sendCount' = ALL_PAIRS.mapBy(_ => 0),
    }
  }

  // Delivers the weekly digest to one eligible active subscriber (covers full, partial, and retried runs)
  action deliverOne(sub: Subscriber): bool = all {
    newsletterEnabled,
    recentDropsCount > 0,
    statuses.get(sub) == "active",
    not((sub, currentWeek).in(delivered)),
    val msg: Delivery = {
      recipient: sub,
      recipientStatus: statuses.get(sub),
      recipientsCount: 1,
      week: currentWeek,
      unsubscribeOwner: sub,
      wasEnabled: newsletterEnabled,
      dropsInWeek: recentDropsCount,
    }
    all {
      newsletterEnabled' = newsletterEnabled,
      currentWeek' = currentWeek,
      recentDropsCount' = recentDropsCount,
      statuses' = statuses,
      delivered' = delivered.union(Set((sub, currentWeek))),
      deliveries' = deliveries.append(msg),
      sendCount' = sendCount.set((sub, currentWeek), sendCount.get((sub, currentWeek)) + 1),
    }
  }

  // No-op digest run when disabled, empty week, or all active subscribers already delivered
  action noopRun: bool = all {
    not(newsletterEnabled) or recentDropsCount == 0 or
      SUBSCRIBERS.forall(s => statuses.get(s) != "active" or (s, currentWeek).in(delivered)),
    newsletterEnabled' = newsletterEnabled,
    currentWeek' = currentWeek,
    recentDropsCount' = recentDropsCount,
    statuses' = statuses,
    delivered' = delivered,
    deliveries' = deliveries,
    sendCount' = sendCount,
  }

  action advanceWeek: bool = all {
    currentWeek < MAX_WEEK,
    nondet nextDrops = oneOf(Set(0, 1, 2))
    all {
      newsletterEnabled' = newsletterEnabled,
      currentWeek' = currentWeek + 1,
      recentDropsCount' = nextDrops,
      statuses' = statuses,
      delivered' = delivered,
      deliveries' = deliveries,
      sendCount' = sendCount,
    }
  }

  action changeStatus(sub: Subscriber, nextStatus: Status): bool = all {
    statuses.get(sub) != nextStatus,
    newsletterEnabled' = newsletterEnabled,
    currentWeek' = currentWeek,
    recentDropsCount' = recentDropsCount,
    statuses' = statuses.set(sub, nextStatus),
    delivered' = delivered,
    deliveries' = deliveries,
    sendCount' = sendCount,
  }

  action toggleEnabled: bool = all {
    newsletterEnabled' = not(newsletterEnabled),
    currentWeek' = currentWeek,
    recentDropsCount' = recentDropsCount,
    statuses' = statuses,
    delivered' = delivered,
    deliveries' = deliveries,
    sendCount' = sendCount,
  }

  action step = any {
    nondet sub = oneOf(SUBSCRIBERS)
    deliverOne(sub),
    noopRun,
    advanceWeek,
    nondet sub = oneOf(SUBSCRIBERS)
    nondet nextStatus = oneOf(Set("active", "pending", "unsubscribed"))
    changeStatus(sub, nextStatus),
    toggleEnabled,
  }

  val InvNoDuplicatePerWeek =
    ALL_PAIRS.forall(pair => sendCount.get(pair) <= 1)

  val InvOnlyActiveReceive =
    deliveries.indices().forall(i => deliveries[i].recipientStatus == "active")

  val InvNoSendWhenEmptyOrDisabled =
    deliveries.indices().forall(i =>
      deliveries[i].wasEnabled and deliveries[i].dropsInWeek > 0
    )

  val InvSingleRecipientIsolation =
    deliveries.indices().forall(i =>
      val d = deliveries[i]
      d.recipientsCount == 1 and d.unsubscribeOwner == d.recipient
    )
}
