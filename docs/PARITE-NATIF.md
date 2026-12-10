# Parité site ↔ application native (relevé automatique)

Produit par /home/claude/tools/parite.py le 10/12/2026 : pour chaque rubrique de l'administration du site, fonctions serveur appelées et part déjà appelée par l'application native. Les fonctions communes (photos terrain, traductions) gonflent un peu chaque total. Ordre de travail convenu avec le propriétaire (10/12/2026) : Studio, Communication (boîtes, diffusion, campagnes), Urgences abeilles, Producteurs, flotte, commandes, Réglages, puis le reste.

```
urgences                 3/42    7%  manque: beeAlertAct, beeAlertAnalyseStaff, beeAlertBoard, beeAlertBodies, beeAlertBodySave, beeAlertBodySettingsSave, beeAlertCrewSet, beeAlertDetail, beeAlertForcesCancel, beeAlertForcesSettingsSave, beeAlertInvoicePrepare, beeAlertInvoiceResend, beeAlertInvoiceSend, beeAlertPayerSet …
boites                   3/28   10%  manque: fieldPhotoAdd, fieldPhotoSlot, inboxAssign, inboxAssignees, inboxAttachmentUrl, inboxBoxCounts, inboxCategories, inboxCategorySave, inboxFeaturesSave, inboxMessage, inboxMessages, inboxOverview, inboxPersonHistory, inboxReply …
producteurs              7/49   14%  manque: cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot, myReputation, orderReviewTargets, pawapaySend, pawapayTransfers, producerAcceptContract, producerAdminRate, producerAnnounce …
mon-profil               3/18   16%  manque: fieldPhotoAdd, fieldPhotoSlot, gestionAddKeyFinish, gestionAddKeyStart, gestionEndSessions, gestionEnrollFinish, gestionEnrollStart, gestionLinkApprove, gestionLinkDeny, gestionLinkPreview, gestionNewRecoveryCodes, gestionRevokeKey, gestionSecurity, translateTexts …
diffusion                4/23   17%  manque: adSave, adsBoard, captureBoard, dashboardJournal, fieldPhotoAdd, fieldPhotoSlot, socialBoard, socialCancelPost, socialConnectForm, socialConnectStart, socialCreatePost, socialDisconnect, socialPostStats, socialRuleDecide …
reglages                33/158  20%  manque: accountAdminView, accountDeletionAdmin, accountNameRequests, accountNameReview, adminCloseAccount, adminRevokeRole, adminSetUserStatus, adminUserHistory, adminUsers, aiSettingsSave, aibSettings, aibSettingsSave, businessCommand, contactsAutoFeed …
api                      3/14   21%  manque: contentTranslations, exchangeRulesBoard, exchangeSave, exchangeSaveEventType, exchangeSaveRule, exchangeSetOutbound, exchangeTest, exchangesBoard, exchangesJournal, fieldPhotoAdd, fieldPhotoSlot
opportunites             3/14   21%  manque: contentDelete, contentList, contentSave, contentTranslationReview, contentTranslationSave, contentTranslations, fieldPhotoAdd, fieldPhotoSlot, mailboxChoices, translateTexts, translationConfig
services                 3/14   21%  manque: contentDelete, contentList, contentSave, contentTranslationReview, contentTranslationSave, contentTranslations, fieldPhotoAdd, fieldPhotoSlot, mailboxChoices, translateTexts, translationConfig
commandes                6/27   22%  manque: cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, emcfBoard, fieldPhotoAdd, fieldPhotoSlot, orderAssign, orderCancelCause, orderNoteAdd, orderRefundDone, orderTeam, ordersExport …
flotte                   8/35   22%  manque: cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, courierAlertHandle, courierAlertsBoard, courierPayoutCancel, courierPayoutCreate, courierPayouts, courierProfileDecide, courierProfileReviews, courierRatingsStaff, courierSosSettings …
evenements               8/33   24%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, entryPayCheck, entryPayRequest, entryQr, entrySettingsSave, evenementDelete, evenementSave, eventAccessGet, eventAudienceSave, eventInviteCreate, eventInviteRevoke, eventTicketingAdmin …
boutique                 7/25   28%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, evenementSave, fieldPhotoAdd, fieldPhotoSlot, formationDelete, productCommand, productReviewApprove, productVariants, productsPendingReview, stockAlerts, stockAlertsSave …
contenus                 3/10   30%  manque: feedAnnounce, feedAnnounceArchive, feedAnnouncementsAdmin, fieldPhotoAdd, fieldPhotoSlot, siteContentAdmin, siteContentSave
blog                     6/18   33%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, evenementSave, fieldPhotoAdd, fieldPhotoSlot, formationDelete, productCommand, toggleCatalogue, translateTexts, translationConfig
formations              11/33   33%  manque: attestationIssue, attestationRevoke, attestationSettingsSave, contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, evenementSave, fieldPhotoAdd, fieldPhotoSlot, formationAttestations, formationCancel, formationCreateCode, formationDelete …
partenaires              3/9    33%  manque: businessCommand, contentTranslations, fieldPhotoAdd, fieldPhotoSlot, partnersPageSave, partnersPageSettings
preparation             14/38   36%  manque: collectionReceiveAtDepot, collectionsForDepot, fieldPhotoAdd, fieldPhotoSlot, fleetDeliveryAction, pickingList, prepCheckRef, prepFinish, prepPhotoUpload, prepPickLot, prepReportIssue, prepResolveIssue, prepStart, prepState …
images-ia                3/8    37%  manque: aiImageGenerate, aiImageSettingsSave, aiImageStudio, fieldPhotoAdd, fieldPhotoSlot
ruchers                  6/16   37%  manque: contentTranslations, cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot, pawapaySend, pawapayTransfers
membre.ruchers           6/16   37%  manque: contentTranslations, cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot, pawapaySend, pawapayTransfers
formulaires              3/7    42%  manque: businessCommand, contentTranslations, fieldPhotoAdd, fieldPhotoSlot
preferences              3/7    42%  manque: fieldPhotoAdd, fieldPhotoSlot, translateTexts, translationConfig
prets                    8/18   44%  manque: contentTranslations, cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot, pawapaySend, pawapayTransfers
membre.prets             8/18   44%  manque: contentTranslations, cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot, pawapaySend, pawapayTransfers
finances                 6/13   46%  manque: cosignCancel, cosignDecide, cosignQueue, cosignRequest, cosignStatus, fieldPhotoAdd, fieldPhotoSlot
directs.$id              6/13   46%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot, liveInvitationRespond, liveJoinRequest, liveWatchPing, turnstileConfig
apiculteurs              3/6    50%  manque: beekeeperBoard, fieldPhotoAdd, fieldPhotoSlot
bienvenue                3/6    50%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot
campagnes                3/6    50%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot
stats                    3/6    50%  manque: fieldPhotoAdd, fieldPhotoSlot, statsAnalysis
materiel                 3/6    50%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot
terrain                  7/13   53%  manque: fieldMissionPhotos, fieldPhotoAdd, fieldPhotoSlot, pushPublicKey, pushSubscribe, pushUnsubscribe
index                    6/11   54%  manque: contentTranslations, dashboardJournal, diagnosticsSummary, fieldPhotoAdd, fieldPhotoSlot
mes-taches               4/7    57%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot
diagnostics              6/10   60%  manque: diagnosticAssign, fieldPhotoAdd, fieldPhotoSlot, updateDiagnostic
notifications            8/13   61%  manque: fieldPhotoAdd, fieldPhotoSlot, pushPublicKey, pushSubscribe, pushUnsubscribe
qr-scan                 14/21   66%  manque: fieldPhotoAdd, fieldPhotoSlot, orderLookup, pickingList, siteOrigin, traceRights, voidUnit
tracabilite             14/21   66%  manque: contentTranslations, fieldPhotoAdd, fieldPhotoSlot, pickingList, siteOrigin, traceRights, voidUnit
studio                  32/47   68%  manque: contentTranslations, destinationKey, fieldPhotoAdd, fieldPhotoSlot, liveSettingsSave, programCancel, programPublish, studioAnnounce, studioAttachDestination, studioOutputAdd, studioOutputFacebook, studioOutputRemove, studioOutputToggle, studioReplayFacebook …
etiquettes              14/20   70%  manque: fieldPhotoAdd, fieldPhotoSlot, pickingList, siteOrigin, traceRights, voidUnit
crm                      8/11   72%  manque: contactErase, fieldPhotoAdd, fieldPhotoSlot
mes-directs             17/20   85%  manque: fieldPhotoAdd, fieldPhotoSlot, trainerStreams
natif total fonctions: 163  registre: 832
```
