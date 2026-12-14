# Parité site ↔ application native (relevé automatique)

Produit par /home/claude/tools/parite.py le 14/12/2026 : pour chaque rubrique de l'administration du site, fonctions serveur appelées et part déjà appelée par l'application native (toute chaîne qui nomme une fonction du registre). Les fonctions communes (traductions, contre-signatures, photos terrain) gonflent un peu chaque total.

```
diffusion                6/23   26%  manque: adSave, adsBoard, captureBoard, dashboardJournal, socialBoard, socialCancelPost, socialConnectForm, socialConnectStart, socialCreatePost, socialDisconnect, socialPostStats, socialRuleDecide, socialRuleSave, socialRulesBoard …
mon-profil               5/18   27%  manque: gestionAddKeyFinish, gestionAddKeyStart, gestionEndSessions, gestionEnrollFinish, gestionEnrollStart, gestionLinkApprove, gestionLinkDeny, gestionLinkPreview, gestionNewRecoveryCodes, gestionRevokeKey, gestionSecurity, translateTexts, translationConfig
evenements              11/33   33%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, entryPayCheck, entryPayRequest, entryQr, entrySettingsSave, evenementDelete, eventAccessGet, eventAudienceSave, eventInviteCreate, eventInviteRevoke, eventTicketingAdmin, eventTicketingSave …
api                      5/14   35%  manque: contentTranslations, exchangeRulesBoard, exchangeSave, exchangeSaveEventType, exchangeSaveRule, exchangeSetOutbound, exchangeTest, exchangesBoard, exchangesJournal
opportunites             5/14   35%  manque: contentDelete, contentList, contentSave, contentTranslationReview, contentTranslationSave, contentTranslations, mailboxChoices, translateTexts, translationConfig
services                 5/14   35%  manque: contentDelete, contentList, contentSave, contentTranslationReview, contentTranslationSave, contentTranslations, mailboxChoices, translateTexts, translationConfig
urgences                15/42   35%  manque: beeAlertAnalyseStaff, beeAlertBodies, beeAlertBodySave, beeAlertBodySettingsSave, beeAlertCrewSet, beeAlertForcesCancel, beeAlertForcesSettingsSave, beeAlertInvoicePrepare, beeAlertInvoiceResend, beeAlertInvoiceSend, beeAlertPayerSet, beeAlertPayoutGridSave, beeAlertPayoutQuote, beeAlertProofsRequest …
producteurs             19/49   38%  manque: cosignCancel, cosignRequest, cosignStatus, myReputation, orderReviewTargets, pawapayTransfers, producerAdminRate, producerAnnounce, producerComplianceGet, producerComplianceSave, producerFileUrl, producerInbox, producerRecordVisit, producerReferralSettingsGet …
boutique                10/25   40%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, formationDelete, productCommand, productReviewApprove, productVariants, productsPendingReview, stockAlerts, stockAlertsSave, toggleCatalogue, translateTexts, translationConfig …
formations              14/33   42%  manque: attestationIssue, attestationRevoke, attestationSettingsSave, contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, formationAttestations, formationCancel, formationCreateCode, formationDelete, formationMarkCompleted, formationRevokeCode, paymentScheduleGet …
boites                  13/28   46%  manque: inboxAssignees, inboxBoxCounts, inboxCategories, inboxCategorySave, inboxFeaturesSave, inboxPersonHistory, inboxSetCategory, inboxTemplateDelete, inboxTemplateSave, inboxTemplates, inboxTransfer, mailboxChoices, mailboxSave, socialInboxBoard …
blog                     9/18   50%  manque: contentTranslationReview, contentTranslationSave, contentTranslations, evenementDelete, formationDelete, productCommand, toggleCatalogue, translateTexts, translationConfig
contenus                 5/10   50%  manque: feedAnnounce, feedAnnounceArchive, feedAnnouncementsAdmin, siteContentAdmin, siteContentSave
partenaires              5/9    55%  manque: businessCommand, contentTranslations, partnersPageSave, partnersPageSettings
preparation             22/38   57%  manque: collectionReceiveAtDepot, collectionsForDepot, pickingList, prepCheckRef, prepPickLot, prepResolveIssue, prepUnpickLot, siteOrigin, svcCheck, svcComplete, svcMine, svcPlan, svcProofUpload, svcTeamList …
directs.$id              8/13   61%  manque: contentTranslations, liveInvitationRespond, liveJoinRequest, liveWatchPing, turnstileConfig
images-ia                5/8    62%  manque: aiImageGenerate, aiImageSettingsSave, aiImageStudio
commandes               17/27   62%  manque: cosignCancel, cosignRequest, cosignStatus, orderAssign, orderCancelCause, orderNoteAdd, orderTeam, ordersExport, ordersOverview, pawapayTransfers
reglages               102/158  64%  manque: accountAdminView, accountNameRequests, accountNameReview, adminUserHistory, businessCommand, contentTranslations, cosignCancel, cosignRequest, cosignStatus, courierRatingsStaff, courierSosSettings, courierStatsView, fleetCourierDocuments, messagingSettings …
flotte                  23/35   65%  manque: cosignCancel, cosignRequest, cosignStatus, courierRatingsStaff, courierSosSettings, courierStatsView, fleetCourierDocuments, pawapayTransfers, staffCourierBroadcast, staffCourierDocSettings, staffCourierStats, staffCourierStatsSettings
ruchers                 11/16   68%  manque: contentTranslations, cosignCancel, cosignRequest, cosignStatus, pawapayTransfers
membre.ruchers          11/16   68%  manque: contentTranslations, cosignCancel, cosignRequest, cosignStatus, pawapayTransfers
formulaires              5/7    71%  manque: businessCommand, contentTranslations
preferences              5/7    71%  manque: translateTexts, translationConfig
prets                   13/18   72%  manque: contentTranslations, cosignCancel, cosignRequest, cosignStatus, pawapayTransfers
membre.prets            13/18   72%  manque: contentTranslations, cosignCancel, cosignRequest, cosignStatus, pawapayTransfers
index                    8/11   72%  manque: contentTranslations, dashboardJournal, diagnosticsSummary
qr-scan                 16/21   76%  manque: orderLookup, pickingList, siteOrigin, traceRights, voidUnit
tracabilite             16/21   76%  manque: contentTranslations, pickingList, siteOrigin, traceRights, voidUnit
finances                10/13   76%  manque: cosignCancel, cosignRequest, cosignStatus
notifications           10/13   76%  manque: pushPublicKey, pushSubscribe, pushUnsubscribe
terrain                 10/13   76%  manque: pushPublicKey, pushSubscribe, pushUnsubscribe
etiquettes              16/20   80%  manque: pickingList, siteOrigin, traceRights, voidUnit
apiculteurs              5/6    83%  manque: beekeeperBoard
bienvenue                5/6    83%  manque: contentTranslations
campagnes                5/6    83%  manque: contentTranslations
stats                    5/6    83%  manque: statsAnalysis
materiel                 5/6    83%  manque: contentTranslations
mes-taches               6/7    85%  manque: contentTranslations
crm                     10/11   90%  manque: contactErase
mes-directs             19/20   95%  manque: trainerStreams
studio                  46/47   97%  manque: contentTranslations
diagnostics             10/10  100%  manque: 
natif total fonctions: 317  registre: 832
```
