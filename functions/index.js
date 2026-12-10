const { initializeApp } = require("firebase-admin/app");
const { getMessaging } = require("firebase-admin/messaging");
const {
  DocumentReference,
  FieldValue,
  GeoPoint,
  Timestamp,
  getFirestore,
} = require("firebase-admin/firestore");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { HttpsError, onCall } = require("firebase-functions/v2/https");


initializeApp();

const firestore = getFirestore();
const excludedCollectionName = "users";
const maxContextCharacters = 48000;

exports.getChatbotDatabaseContext = onCall(
  {
    region: "asia-southeast2",
    timeoutSeconds: 540,
    memory: "1GiB",
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Silakan login terlebih dahulu.");
    }

    if (request.auth.token.admin !== true) {
      throw new HttpsError(
        "permission-denied",
        "Akses chatbot seluruh database hanya tersedia untuk admin.",
      );
    }

    const question = request.data?.question;
    if (typeof question !== "string" || question.trim().length === 0) {
      throw new HttpsError("invalid-argument", "Pertanyaan tidak boleh kosong.");
    }
    if (question.length > 1000) {
      throw new HttpsError(
        "invalid-argument",
        "Pertanyaan terlalu panjang (maksimal 1000 karakter).",
      );
    }

    try {
      const documents = [];
      const rootCollections = await firestore.listCollections();
      await Promise.all(
        rootCollections
          .filter((collection) => !containsUsersCollection(collection.path))
          .map((collection) => collectCollection(collection, documents)),
      );

      const keywords = extractKeywords(question);
      const matches = documents
        .map((document) => ({
          ...document,
          score: scoreDocument(document.text, keywords),
        }))
        .filter((document) => document.score > 0)
        .sort(
          (left, right) =>
            right.score - left.score || left.path.localeCompare(right.path),
        );

      let context = "";
      let includedDocuments = 0;
      for (const document of matches) {
        const separator = context.length === 0 ? "" : "\n";
        const remainingCharacters =
          maxContextCharacters - context.length - separator.length;
        if (remainingCharacters <= 0) break;

        const text =
          document.text.length > remainingCharacters
            ? document.text.slice(0, remainingCharacters)
            : document.text;
        context += `${separator}${text}`;
        includedDocuments += 1;
        if (text.length < document.text.length) break;
      }

      const truncationNotice =
        includedDocuments < matches.length
          ? "\n[Hasil relevan dipotong agar muat dalam konteks AI.]"
          : "";

      return {
        context:
          `Dokumen non-users diperiksa: ${documents.length}. ` +
          `Dokumen relevan: ${includedDocuments}.\n` +
          (context || "Tidak ditemukan dokumen yang cocok.") +
          truncationNotice,
      };
    } catch (error) {
      console.error("Gagal mencari konteks database chatbot:", error);
      throw new HttpsError(
        "internal",
        "Gagal mencari data database untuk chatbot.",
      );
    }
  },
);

const premiumPackages = {
  1: 15000,
  3: 42000,
  6: 78000,
  12: 144000,
};

function addCalendarMonths(timestamp, months) {
  const date = timestamp.toDate();
  const originalDay = date.getUTCDate();
  date.setUTCDate(1);
  date.setUTCMonth(date.getUTCMonth() + months);
  const lastDayOfMonth = new Date(
    Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0),
  ).getUTCDate();
  date.setUTCDate(Math.min(originalDay, lastDayOfMonth));
  return Timestamp.fromDate(date);
}

function requireAuthenticatedUser(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Silakan login terlebih dahulu.");
  }
  return request.auth.uid;
}

function requirePremiumAdmin(request) {
  requireAuthenticatedUser(request);
  if (request.auth.token.admin !== true) {
    throw new HttpsError(
      "permission-denied",
      "Pengelolaan premium hanya tersedia untuk admin.",
    );
  }
}

async function getOwnedVerifiedRestaurant(request, restaurantId) {
  const uid = requireAuthenticatedUser(request);
  if (typeof restaurantId !== "string" || restaurantId.trim().length === 0) {
    throw new HttpsError("invalid-argument", "Resto tidak valid.");
  }

  const [userSnapshot, restaurantSnapshot] = await Promise.all([
    firestore.collection("users").doc(uid).get(),
    firestore.collection("restaurants").doc(restaurantId).get(),
  ]);
  const role = userSnapshot.data()?.role;
  const restaurant = restaurantSnapshot.data();

  if (
    !["owner", "Pemilik Resto", "Pemilik Restoran"].includes(role) ||
    !restaurantSnapshot.exists ||
    restaurant?.ownerId !== uid
  ) {
    throw new HttpsError(
      "permission-denied",
      "Resto ini bukan milik akun Anda.",
    );
  }
  if (restaurant.status !== "verified") {
    throw new HttpsError(
      "failed-precondition",
      "Resto harus terverifikasi untuk menggunakan Premium.",
    );
  }

  return {
    uid,
    ref: restaurantSnapshot.ref,
    data: restaurant,
  };
}

exports.getOwnerPremiumData = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    const { uid, ref, data } = await getOwnedVerifiedRestaurant(
      request,
      request.data?.restaurantId,
    );
    const [configSnapshot, requestsSnapshot] = await Promise.all([
      firestore.collection("app_config").doc("premium").get(),
      firestore
        .collection("premium_requests")
        .where("restaurantId", "==", ref.id)
        .get(),
    ]);

    const latestRequest = requestsSnapshot.docs
      .map((doc) => ({ id: doc.id, ...doc.data() }))
      .sort((left, right) => {
        const leftTime = left.createdAt?.toMillis?.() ?? 0;
        const rightTime = right.createdAt?.toMillis?.() ?? 0;
        return rightTime - leftTime;
      })[0];

    return {
      restaurantId: ref.id,
      ownerId: uid,
      trialUsed:
        data.premiumTrialUsed === true ||
        data.premiumEverActivated === true,
      boostUntil:
        data.boostUntil instanceof Timestamp
          ? data.boostUntil.toMillis()
          : null,
      qrisImageUrl: configSnapshot.data()?.qrisImageUrl ?? null,
      latestRequest: latestRequest
        ? {
            id: latestRequest.id,
            status: latestRequest.status,
            durationMonths: latestRequest.durationMonths,
            amount: latestRequest.amount,
            createdAt: latestRequest.createdAt?.toMillis?.() ?? null,
          }
        : null,
    };
  },
);

exports.startPremiumTrial = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    const { ref } = await getOwnedVerifiedRestaurant(
      request,
      request.data?.restaurantId,
    );
    const now = Timestamp.now();
    const trialEndsAt = Timestamp.fromMillis(
      now.toMillis() + 7 * 24 * 60 * 60 * 1000,
    );

    await firestore.runTransaction(async (transaction) => {
      const restaurantSnapshot = await transaction.get(ref);
      const restaurant = restaurantSnapshot.data();
      if (
        restaurant.premiumTrialUsed === true ||
        restaurant.premiumEverActivated === true
      ) {
        throw new HttpsError(
          "failed-precondition",
          "Free trial hanya bisa digunakan satu kali.",
        );
      }

      const currentBoostUntil = restaurant.boostUntil;
      if (
        currentBoostUntil instanceof Timestamp &&
        currentBoostUntil.toMillis() > now.toMillis()
      ) {
        throw new HttpsError(
          "failed-precondition",
          "Premium resto masih aktif.",
        );
      }

      transaction.update(ref, {
        premiumTrialUsed: true,
        boostUntil: trialEndsAt,
        premiumUpdatedAt: now,
      });
    });

    return { boostUntil: trialEndsAt.toMillis() };
  },
);

exports.submitPremiumRequest = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    const { uid, ref } = await getOwnedVerifiedRestaurant(
      request,
      request.data?.restaurantId,
    );
    const durationMonths = Number(request.data?.durationMonths);
    const amount = premiumPackages[durationMonths];
    const paymentProofUrl = request.data?.paymentProofUrl;
    if (!amount) {
      throw new HttpsError("invalid-argument", "Durasi paket tidak valid.");
    }
    if (
      typeof paymentProofUrl !== "string" ||
      !paymentProofUrl.startsWith("https://res.cloudinary.com/")
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Bukti pembayaran tidak valid.",
      );
    }

    const configSnapshot = await firestore
      .collection("app_config")
      .doc("premium")
      .get();
    if (!configSnapshot.data()?.qrisImageUrl) {
      throw new HttpsError(
        "failed-precondition",
        "QRIS pembayaran belum tersedia.",
      );
    }

    const existingRequest = await firestore
      .collection("premium_requests")
      .where("restaurantId", "==", ref.id)
      .where("status", "==", "pending_review")
      .limit(1)
      .get();
    if (!existingRequest.empty) {
      throw new HttpsError(
        "failed-precondition",
        "Masih ada pengajuan Premium yang menunggu verifikasi.",
      );
    }

    const requestRef = await firestore.collection("premium_requests").add({
      restaurantId: ref.id,
      restaurantName: (await ref.get()).data()?.name ?? "",
      ownerId: uid,
      durationMonths,
      amount,
      paymentProofUrl,
      status: "pending_review",
      createdAt: Timestamp.now(),
    });

    return { requestId: requestRef.id };
  },
);

exports.getPremiumAdminData = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    requirePremiumAdmin(request);
    const now = Timestamp.now();
    const [configSnapshot, requestsSnapshot, restaurantsSnapshot] =
      await Promise.all([
        firestore.collection("app_config").doc("premium").get(),
        firestore
          .collection("premium_requests")
          .where("status", "==", "pending_review")
          .get(),
        firestore
          .collection("restaurants")
          .where("boostUntil", ">", now)
          .get(),
      ]);

    const pendingRequests = requestsSnapshot.docs
      .map((doc) => {
        const data = doc.data();
        return {
          id: doc.id,
          ...data,
          createdAt: data.createdAt?.toMillis?.() ?? null,
        };
      })
      .sort((left, right) => (right.createdAt ?? 0) - (left.createdAt ?? 0));

    const activeBoosts = restaurantsSnapshot.docs
      .map((doc) => ({ id: doc.id, ...doc.data() }))
      .filter(
        (restaurant) =>
          restaurant.status === "verified" &&
          restaurant.boostUntil instanceof Timestamp &&
          restaurant.boostUntil.toMillis() > now.toMillis(),
      )
      .map((restaurant) => ({
        id: restaurant.id,
        name: restaurant.name ?? "",
        boostUntil: restaurant.boostUntil.toMillis(),
      }))
      .sort((left, right) => left.boostUntil - right.boostUntil);

    return {
      qrisImageUrl: configSnapshot.data()?.qrisImageUrl ?? null,
      pendingRequests,
      activeBoosts,
    };
  },
);

exports.setPremiumQris = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    requirePremiumAdmin(request);
    const qrisImageUrl = request.data?.qrisImageUrl;
    if (
      typeof qrisImageUrl !== "string" ||
      !qrisImageUrl.startsWith("https://res.cloudinary.com/")
    ) {
      throw new HttpsError("invalid-argument", "URL QRIS tidak valid.");
    }

    await firestore.collection("app_config").doc("premium").set(
      {
        qrisImageUrl,
        updatedAt: Timestamp.now(),
        updatedBy: request.auth.uid,
      },
      { merge: true },
    );
    return { success: true };
  },
);

exports.reviewPremiumRequest = onCall(
  { region: "asia-southeast2" },
  async (request) => {
    requirePremiumAdmin(request);
    const requestId = request.data?.requestId;
    const decision = request.data?.decision;
    if (
      typeof requestId !== "string" ||
      !["approved", "rejected"].includes(decision)
    ) {
      throw new HttpsError("invalid-argument", "Keputusan tidak valid.");
    }

    const premiumRequestRef = firestore
      .collection("premium_requests")
      .doc(requestId);
    const now = Timestamp.now();
    await firestore.runTransaction(async (transaction) => {
      const requestSnapshot = await transaction.get(premiumRequestRef);
      const premiumRequest = requestSnapshot.data();
      if (!requestSnapshot.exists || premiumRequest.status !== "pending_review") {
        throw new HttpsError(
          "failed-precondition",
          "Pengajuan ini sudah diproses atau tidak ditemukan.",
        );
      }

      const restaurantRef = firestore
        .collection("restaurants")
        .doc(premiumRequest.restaurantId);
      const restaurantSnapshot = await transaction.get(restaurantRef);
      if (!restaurantSnapshot.exists) {
        throw new HttpsError("not-found", "Resto tidak ditemukan.");
      }
      if (restaurantSnapshot.data().status !== "verified") {
        throw new HttpsError(
          "failed-precondition",
          "Boost hanya dapat diaktifkan untuk resto terverifikasi.",
        );
      }

      const update = {
        status: decision,
        reviewedAt: now,
        reviewedBy: request.auth.uid,
      };
      if (decision === "approved") {
        const currentBoostUntil = restaurantSnapshot.data().boostUntil;
        const startMillis =
          currentBoostUntil instanceof Timestamp &&
          currentBoostUntil.toMillis() > now.toMillis()
            ? currentBoostUntil.toMillis()
            : now.toMillis();
        const boostUntil = addCalendarMonths(
          Timestamp.fromMillis(startMillis),
          premiumRequest.durationMonths,
        );
        transaction.update(restaurantRef, {
          boostUntil,
          premiumEverActivated: true,
          premiumUpdatedAt: now,
          premiumUpdatedBy: request.auth.uid,
        });
        update.boostUntil = boostUntil;
      }
      transaction.update(premiumRequestRef, update);
    });

    return { success: true };
  },
);

exports.deliverNotificationToDevices = onDocumentCreated(
  {
    document: "notifications/{notificationId}",
    region: "asia-southeast2",
  },
  async (event) => {
    const notification = event.data?.data();
    const recipientId = notification?.recipientId ?? notification?.userId;
    const title = notification?.title;
    const body = notification?.body ?? notification?.message;
    if (
      typeof recipientId !== "string" ||
      recipientId.length === 0 ||
      typeof title !== "string" ||
      title.length === 0 ||
      typeof body !== "string"
    ) {
      console.warn("Skipping notification without a valid recipient or text.");
      return;
    }

    const userRef = firestore.collection("users").doc(recipientId);
    const [userSnapshot, deviceTokens] = await Promise.all([
      userRef.get(),
      userRef.collection("fcmTokens").get(),
    ]);
    const tokensByValue = new Map(
      deviceTokens.docs
        .map((document) => ({
          token: document.data().token,
          ref: document.ref,
        }))
        .filter((entry) => typeof entry.token === "string")
        .map((entry) => [entry.token, entry.ref]),
    );
    const legacyToken = userSnapshot.data()?.fcmToken;
    if (typeof legacyToken === "string" && legacyToken.length > 0) {
      tokensByValue.set(legacyToken, tokensByValue.get(legacyToken) ?? null);
    }
    const tokens = [...tokensByValue.keys()];
    if (tokens.length === 0) {
      console.info(`No registered device tokens for user ${recipientId}.`);
      return;
    }

    const payloadData = Object.fromEntries(
      Object.entries(notification.data ?? {})
        .filter(([, value]) =>
          ["string", "number", "boolean"].includes(typeof value),
        )
        .map(([key, value]) => [key, String(value)]),
    );
    const invalidTokens = [];
    for (let offset = 0; offset < tokens.length; offset += 500) {
      const tokenBatch = tokens.slice(offset, offset + 500);
      const result = await getMessaging().sendEachForMulticast({
        tokens: tokenBatch,
        notification: { title, body },
        data: {
          ...payloadData,
          type: String(notification.type ?? ""),
          notificationId: event.params.notificationId,
        },
        android: {
          priority: "high",
          notification: { channelId: "nyam_makanan_channel" },
        },
        apns: { payload: { aps: { sound: "default" } } },
      });

      result.responses.forEach((response, index) => {
        if (
          !response.success &&
          [
            "messaging/invalid-registration-token",
            "messaging/registration-token-not-registered",
          ].includes(response.error?.code)
        ) {
          invalidTokens.push(tokenBatch[index]);
        }
      });
    }

    for (const token of invalidTokens) {
      const tokenRef = tokensByValue.get(token);
      if (tokenRef) await tokenRef.delete();
      if (legacyToken === token) {
        await userRef.update({ fcmToken: FieldValue.delete() });
      }
    }
  },
);

async function collectCollection(collection, documents) {
  if (containsUsersCollection(collection.path)) return;

  const snapshot = await collection.get();
  for (const document of snapshot.docs) {
    const data = serializeValue(document.data());
    const text = JSON.stringify({
      collection: collection.path,
      documentId: document.id,
      data,
    });

    documents.push({ path: `${collection.path}/${document.id}`, text });

    const subcollections = await document.ref.listCollections();
    await Promise.all(
      subcollections
        .filter((subcollection) => !containsUsersCollection(subcollection.path))
        .map((subcollection) => collectCollection(subcollection, documents)),
    );
  }
}

function containsUsersCollection(path) {
  return path
    .split("/")
    .some((segment) => segment.toLowerCase() === excludedCollectionName);
}

function serializeValue(value) {
  if (value instanceof Timestamp) return value.toDate().toISOString();
  if (value instanceof GeoPoint) {
    return { latitude: value.latitude, longitude: value.longitude };
  }
  if (value instanceof DocumentReference) return value.path;
  if (Array.isArray(value)) return value.map(serializeValue);
  if (value && typeof value === "object") {
    return Object.fromEntries(
      Object.entries(value).map(([key, nestedValue]) => [
        key,
        serializeValue(nestedValue),
      ]),
    );
  }
  return value;
}

function extractKeywords(question) {
  const stopWords = new Set([
    "ada",
    "apa",
    "atau",
    "bagaimana",
    "bisa",
    "dan",
    "dari",
    "dengan",
    "di",
    "ke",
    "mana",
    "mau",
    "saya",
    "tolong",
    "untuk",
    "yang",
  ]);
  return [
    ...new Set(
      question
        .toLowerCase()
        .match(/[a-z0-9]+/g)
        .filter((word) => word.length > 2 && !stopWords.has(word)),
    ),
  ];
}

function scoreDocument(text, keywords) {
  if (keywords.length === 0) return 1;
  const normalizedText = text.toLowerCase();
  return keywords.reduce(
    (score, keyword) => score + (normalizedText.includes(keyword) ? 1 : 0),
    0,
  );
}
