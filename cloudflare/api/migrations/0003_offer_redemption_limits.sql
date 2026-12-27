CREATE TRIGGER IF NOT EXISTS trg_offer_redemption_limits
BEFORE INSERT ON offer_redemptions
WHEN
  (SELECT max_uses FROM offers WHERE id=NEW.offer_id) IS NOT NULL
  AND (SELECT COUNT(*) FROM offer_redemptions WHERE offer_id=NEW.offer_id) >=
      (SELECT max_uses FROM offers WHERE id=NEW.offer_id)
BEGIN
  SELECT RAISE(ABORT, 'offer usage limit reached');
END;

CREATE TRIGGER IF NOT EXISTS trg_offer_redemption_per_user
BEFORE INSERT ON offer_redemptions
WHEN
  (SELECT COUNT(*) FROM offer_redemptions WHERE offer_id=NEW.offer_id AND customer_id=NEW.customer_id) >=
  (SELECT per_user_limit FROM offers WHERE id=NEW.offer_id)
BEGIN
  SELECT RAISE(ABORT, 'offer per-user limit reached');
END;
