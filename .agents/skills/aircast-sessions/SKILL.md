---
name: aircast-sessions
description: Implement or review AirCast streaming allowances, rewarded ads, PRO entitlements, trial, friend coupons, points, or companion check-ins.
---

Free sessions start with 45 minutes. Show a dismissible prompt with five minutes left. An opt-in completed AdMob ad grants 45 minutes, available before Start or as a live extension. Verify Android capture continuity during the ad before claiming seamless live extensions. Apply each verified reward once and preserve remaining allowance across reconnects.

Use RevenueCat for monthly and yearly paid PRO. The one-time seven-day signup trial is a separate grant. Do not tie the trial to check-ins or start billing on signup alone.

The rewards cycle allows one check-in per account day. A missed day resets progress to zero. Day seven awards points once and the next eligible day starts a new cycle. Previously earned points survive a reset. Treat the companion as an optional presentation for confirmed reward states.

Keep media local. Use account-side validation for grants and redemptions. Firebase is a proposed backend. Coupon benefits, subscription prices, redemption values, and daily ad limits are open product decisions.
