# HappyWedz app — notification requirements

Status: draft, 15 Dec 2026. Covers the user (couple) app only; the vendor app is out of scope.

## 1. Where things stand today

The app sends **no notifications of any kind**.

- No push: `firebase_messaging` is not installed, no device token is collected, nothing is sent to the backend.
- No local reminders: no `flutter_local_notifications` (or similar) package.
- Android: `POST_NOTIFICATIONS` permission (needed on Android 13+) is not in the manifest.
- iOS: Push Notifications capability is not enabled; no APNs key is uploaded to Firebase.
- No in-app notification list (bell icon / notification screen).
- The website (`backend/src`) has no user notifications either, so there is no existing backend flow to reuse.

Firebase itself is already set up (project `happywedz-9e055`, `Firebase.initializeApp()` runs at start-up), so Firebase Cloud Messaging (FCM) is the natural choice.

## 2. Notification types

Legend:

- **Type**: *Push* is sent by the backend through FCM. *Local* is scheduled on the phone by the app, with no backend needed. *In-app* appears only in the notification list.
- **Priority**: P1 means needed for launch, P2 means next, P3 means nice to have.
- **Opens**: the screen the notification should open when tapped.

### 2.1 Vendor enquiries and chat (Inbox)

Couples contact vendors from the vendor page (Quick enquiry, Request pricing) and talk to them in Inbox (`/messages/user`). Today the user only sees a reply if they open Inbox.

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| New message from vendor | Vendor sends a chat message | Push | P1 | That chat conversation |
| Enquiry received by vendor | User submits Quick enquiry / Request pricing | In-app (optional push) | P2 | Inbox |
| Vendor replied to your enquiry | First vendor reply to an enquiry | Push | P1 | That chat conversation |
| Vendor sent a quotation / price | Vendor shares pricing in reply | Push | P2 | That chat conversation |
| No reply yet | No vendor reply 48 h after an enquiry; suggest similar vendors | Push | P3 | Similar vendors list |

Rules: group several messages from the same vendor into one notification; do not push for a message the user is already viewing.

### 2.2 Bookings and payments (My Bookings, Honeymoon: hotel, flight, cab, insurance)

Booking statuses already used in the app: pending, confirmed, cancelled, failed, refund.

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| Booking confirmed | Status becomes confirmed / ticketed | Push | P1 | Booking detail |
| Booking failed | Status becomes failed after payment | Push | P1 | Booking detail |
| Booking cancelled | Cancelled by user, supplier or vendor | Push | P1 | Booking detail |
| Payment received | Razorpay / wallet payment success | Push | P1 | Booking detail |
| Payment failed or pending | Payment not completed | Push | P1 | Booking detail (retry) |
| Refund initiated / completed | Refund status change | Push | P1 | Booking detail |
| Flight schedule change | Supplier reports time change | Push | P1 | Trip detail |
| Trip reminder | 24 h before check-in, flight or cab pick-up | Push or Local | P2 | Trip detail |
| Insurance policy issued | Policy document ready | Push | P2 | Trip detail |

### 2.3 Planning tools (Planning tab)

These can be **local** notifications built from data the app already has, so they need no backend work.

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| Checklist task due | Task due date reached (or 1 day before) | Local | P2 | Checklist |
| Weekly checklist summary | Weekly: "5 tasks left this month" | Local | P3 | Checklist |
| Wedding countdown milestones | 100 / 30 / 7 / 1 days before `wedding_date` | Local | P2 | Planning tab |
| Wedding date missing or passed | Date not set, or already past | Local (once) | P3 | Profile |
| Budget limit crossed | Spending goes over a category or total budget | Local or In-app | P3 | Budget |

### 2.4 Guests, E-Invites and Wedding Website

Guests RSVP through the shared e-invite and wedding website links (RSVP tab exists in E-Invites share screen).

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| New RSVP received | A guest responds | Push (batched) | P1 | E-Invite RSVP tab / Guestlist |
| Daily RSVP summary | Daily, if new RSVPs: "8 new RSVPs, 3 declined" | Push | P2 | RSVP tab |
| RSVP deadline reminder | Before the RSVP deadline, with pending count | Push or Local | P3 | Guestlist |
| Wedding website published | Website goes live | In-app | P3 | My wedding websites |
| Website draft not finished | Draft untouched for 7 days | Local | P3 | Website editor |

Rules: never one push per RSVP on a big guest list; batch at least hourly.

### 2.5 Moments+ and Wedding Album

Guests upload a selfie and get matched to event photos.

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| Your photos are ready | Selfie matching finished, photos found | Push | P1 | Moments+ My photos |
| New photos added to the album | Photographer uploads more photos | Push | P2 | Album |
| Album shared with you | Couple / photographer shares an album | Push | P2 | Album |

### 2.6 Account and security

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| New sign-in on another device | Login from a new device | Push | P2 | Profile |
| Account deleted / data request done | Account deletion completed | Email (push not possible after deletion) | P2 | — |

### 2.7 Content and engagement

Marketing notifications must be **opt-in** and sent rarely.

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| Real wedding story approved / published | Admin approves a shared story | Push | P2 | The story |
| Story needs changes | Admin rejects with a reason | Push | P2 | Share your story |
| Review published | User's vendor review goes live | In-app | P3 | Vendor page |
| Wishlist vendor offer | A wishlisted vendor adds an offer or price drop | Push (opt-in) | P3 | Vendor page |
| New blog / ideas for your city | Weekly digest | Push (opt-in) | P3 | Blog / Ideas |
| Festive / muhurat dates | Admin campaign | Push (opt-in) | P3 | Campaign link |

### 2.8 App

| Notification | Trigger | Type | Priority | Opens |
|---|---|---|---|---|
| Important app update | Forced or recommended update | Push (admin) | P3 | Store page |

## 3. What the app needs (Flutter)

1. Add `firebase_messaging` (push) and `flutter_local_notifications` (local reminders and showing pushes while the app is open).
2. Ask for notification permission at a useful moment, not on first launch. For example, after the first enquiry, or when the user opens Inbox or Planning.
3. Get the FCM token. Send it to the backend after login, and again whenever it changes. On logout, tell the backend to remove it.
4. Handle a tap on a notification in all three app states (open, background, killed) and open the screen named in the payload.
5. Android: add `POST_NOTIFICATIONS` to the manifest, a notification icon, and channels such as `chat`, `bookings`, `planning` and `promotions`, so users can mute one kind.
6. iOS: enable Push Notifications and Background Modes > Remote notifications in Xcode; add `GoogleService-Info.plist` (currently missing from the repo).
7. In-app notification list (bell icon) backed by the backend, with read/unread state. This can come after push.
8. Settings screen: on/off per category (Chat, Bookings, RSVPs, Planning reminders, Offers & tips).

## 4. What the backend needs

1. **Device token API**:
   - `POST /devices` with `{ token, platform, appVersion }`, tied to the logged-in user.
   - `DELETE /devices/:token` on logout.
   - Remove a token when FCM reports it as invalid.
2. **Send service** using Firebase Admin SDK (server key / service account kept on the server only).
3. **Triggers** in the existing flows, which call the send service for the events in section 2:
   - Chat messages
   - Enquiry replies
   - Booking, payment and refund status changes
   - RSVPs
   - Moments+ matching
   - Story approval
4. **Payload format**, the same for all events:
   `{ "type": "chat_message", "id": "<conversation or booking id>", "title": "...", "body": "..." }`. The app uses `type` and `id` to open the right screen.
5. **Notification history API** for the in-app list: `GET /notifications`, `PATCH /notifications/:id/read`.
6. **User preferences API** to store the per-category on/off settings, and respect them before sending.
7. **Batching** for RSVPs and chat bursts, and quiet hours: no non-urgent pushes between 10 pm and 8 am IST.

## 5. Accounts and keys needed

- **Apple:** an APNs Auth Key (.p8) from the Apple Developer account, uploaded in Firebase Console > Project settings > Cloud Messaging. Without it, iPhone push will not work.
- **Firebase:** a service account for the backend to send pushes. Store it as a server secret, never in the app.

## 6. Suggested rollout

1. **Phase 1 (P1):** device token API, chat and enquiry replies, booking/payment/refund updates, Moments+ photos ready, RSVP alerts.
2. **Phase 2 (P2):** local planning reminders (checklist, countdown), trip reminders, story approval, notification settings screen.
3. **Phase 3 (P3):** in-app notification list, opt-in offers and content digests, admin campaigns.

## 7. Open questions

1. Does the backend already record when a vendor replies or a booking status changes, so we can hook into it? Or do these events need new code?
2. Should couples also get an email for booking and payment events, or push only?
3. Who can send marketing/campaign pushes, and how often at most?
4. Is the Moments+ photo matching done by our backend or by a third party, and can it call us when it finishes?
