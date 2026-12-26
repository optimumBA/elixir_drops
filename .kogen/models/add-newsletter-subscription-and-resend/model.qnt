module newsletter {
  type Email = str
  type Ip = str
  type Status = str

  type Subscriber = {
    status: Status,
    confirmToken: int,
    confirmExpiresAt: int,
    lastSentHour: int,
    unsubscribeToken: int,
  }

  pure val EMAILS: Set[Email] = Set("a@ex.com", "b@ex.com", "c@ex.com")
  pure val IPS: Set[Ip] = Set("ip1", "ip2")
  pure val TOKEN_TTL_HOURS: int = 168
  pure val MAX_IP_PER_HOUR: int = 10

  var newsletterEnabled: bool
  var hour: int
  var nextToken: int
  var subscribers: Email -> Subscriber
  var emailSendsThisHour: Email -> int
  var ipAcceptedThisHour: Ip -> int
  var emailsSentWhileDisabled: int

  action init = all {
    nondet en = oneOf(Set(true, false))
    newsletterEnabled' = en,
    hour' = 1,
    nextToken' = 1,
    subscribers' = Map(),
    emailSendsThisHour' = EMAILS.mapBy(_ => 0),
    ipAcceptedThisHour' = IPS.mapBy(_ => 0),
    emailsSentWhileDisabled' = 0,
  }

  action advanceHour = all {
    hour < 200,
    hour' = hour + 1,
    newsletterEnabled' = newsletterEnabled,
    nextToken' = nextToken,
    subscribers' = subscribers,
    emailSendsThisHour' = EMAILS.mapBy(_ => 0),
    ipAcceptedThisHour' = IPS.mapBy(_ => 0),
    emailsSentWhileDisabled' = emailsSentWhileDisabled,
  }

  action postSubscribe(email: Email, ip: Ip): bool = all {
    newsletterEnabled' = newsletterEnabled,
    hour' = hour,
    emailsSentWhileDisabled' = emailsSentWhileDisabled,
    if (not(newsletterEnabled)) all {
      nextToken' = nextToken,
      subscribers' = subscribers,
      emailSendsThisHour' = emailSendsThisHour,
      ipAcceptedThisHour' = ipAcceptedThisHour,
    } else if (ipAcceptedThisHour.get(ip) >= MAX_IP_PER_HOUR) all {
      nextToken' = nextToken,
      subscribers' = subscribers,
      emailSendsThisHour' = emailSendsThisHour,
      ipAcceptedThisHour' = ipAcceptedThisHour,
    } else if (email.in(subscribers.keys()) and subscribers.get(email).status == "active") all {
      nextToken' = nextToken,
      subscribers' = subscribers,
      emailSendsThisHour' = emailSendsThisHour,
      ipAcceptedThisHour' = ipAcceptedThisHour.set(ip, ipAcceptedThisHour.get(ip) + 1),
    } else if (emailSendsThisHour.get(email) >= 1) all {
      nextToken' = nextToken,
      subscribers' = subscribers,
      emailSendsThisHour' = emailSendsThisHour,
      ipAcceptedThisHour' = ipAcceptedThisHour.set(ip, ipAcceptedThisHour.get(ip) + 1),
    } else all {
      val tok = nextToken
      val sub: Subscriber = {
        status: "pending",
        confirmToken: tok,
        confirmExpiresAt: hour + TOKEN_TTL_HOURS,
        lastSentHour: hour,
        unsubscribeToken: if (email.in(subscribers.keys()) and subscribers.get(email).unsubscribeToken > 0)
          subscribers.get(email).unsubscribeToken
        else
          tok + 1000,
      }
      all {
        nextToken' = nextToken + 1,
        subscribers' = subscribers.put(email, sub),
        emailSendsThisHour' = emailSendsThisHour.set(email, emailSendsThisHour.get(email) + 1),
        ipAcceptedThisHour' = ipAcceptedThisHour.set(ip, ipAcceptedThisHour.get(ip) + 1),
      }
    }
  }

  action getReadOnly: bool = all {
    newsletterEnabled' = newsletterEnabled,
    hour' = hour,
    nextToken' = nextToken,
    subscribers' = subscribers,
    emailSendsThisHour' = emailSendsThisHour,
    ipAcceptedThisHour' = ipAcceptedThisHour,
    emailsSentWhileDisabled' = emailsSentWhileDisabled,
  }

  action postConfirm(email: Email, tok: int): bool = all {
    newsletterEnabled' = newsletterEnabled,
    hour' = hour,
    nextToken' = nextToken,
    emailSendsThisHour' = emailSendsThisHour,
    ipAcceptedThisHour' = ipAcceptedThisHour,
    emailsSentWhileDisabled' = emailsSentWhileDisabled,
    if (email.in(subscribers.keys())) {
      val s = subscribers.get(email)
      if (s.status == "pending" and s.confirmToken == tok and hour <= s.confirmExpiresAt) {
        subscribers' = subscribers.put(email, {
          ...s,
          status: "active",
          confirmToken: 0,
          confirmExpiresAt: 0,
        })
      } else {
        subscribers' = subscribers
      }
    } else {
      subscribers' = subscribers
    }
  }

  action postUnsubscribe(email: Email, tok: int): bool = all {
    newsletterEnabled' = newsletterEnabled,
    hour' = hour,
    nextToken' = nextToken,
    emailSendsThisHour' = emailSendsThisHour,
    ipAcceptedThisHour' = ipAcceptedThisHour,
    emailsSentWhileDisabled' = emailsSentWhileDisabled,
    if (email.in(subscribers.keys())) {
      val s = subscribers.get(email)
      if (tok > 0 and s.unsubscribeToken == tok) {
        subscribers' = subscribers.put(email, {
          ...s,
          status: "unsubscribed",
          confirmToken: 0,
          confirmExpiresAt: 0,
          unsubscribeToken: 0,
        })
      } else {
        subscribers' = subscribers
      }
    } else {
      subscribers' = subscribers
    }
  }

  action step = any {
    advanceHour,
    getReadOnly,
    nondet email = oneOf(EMAILS)
    nondet ip = oneOf(IPS)
    postSubscribe(email, ip),
    nondet email = oneOf(EMAILS)
    nondet tok = oneOf(0.to(5))
    postConfirm(email, tok),
    nondet email = oneOf(EMAILS)
    nondet tok = oneOf(Set(0, 1001, 1002, 1003, 1004, 1005))
    postUnsubscribe(email, tok),
  }

  val InvValidStatus = subscribers.keys().forall(e =>
    subscribers.get(e).status.in(Set("pending", "active", "unsubscribed"))
  )

  val InvUnsubscribedClearsTokens = subscribers.keys().forall(e =>
    val s = subscribers.get(e)
    s.status == "unsubscribed" implies (s.confirmToken == 0 and s.unsubscribeToken == 0)
  )

  val InvRateLimits =
    EMAILS.forall(e => emailSendsThisHour.get(e) <= 1) and
    IPS.forall(ip => ipAcceptedThisHour.get(ip) <= MAX_IP_PER_HOUR)

  val InvDisabledStaysEmpty =
    not(newsletterEnabled) implies (subscribers.keys().size() == 0 and emailsSentWhileDisabled == 0)
}
