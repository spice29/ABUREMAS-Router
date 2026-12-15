# 📶 ABUREMAS Router

تطبيق iOS / iPadOS لمراقبة راوتر **Huawei 5G CPE Pro (H112-370)** — لوحة إشارة كاملة بنفس فكرة HW Manager، بس كتطبيق أصلي (SwiftUI).

## المزايا (v1.0)
- تسجيل دخول للراوتر (SCRAM للفيرموير الجديد + الطريقة القديمة)، وكلمة المرور في Keychain.
- لوحة الإشارة: RSSI، RSRP، RSRQ، SINR (بالنسبة والتقييم)، PCI، CELL ID، eNB، TAC، الهوائي، TXPower، MCS، TBS، QAM، CQI، التردد، EARFCN، العرض، و 5G (N78).
- المشغّل والدولة، حالة الاتصال ومدته، الـIP والـDNS، الباندات المسموحة.
- سرعة التنزيل والرفع مباشرة.
- البيانات الخام من الراوتر مع زر مشاركة.
- تحديث تلقائي (1–5 ثواني) + سحب للتحديث.

## البناء (بدون ماك)
كل `push` على `main` يشغّل GitHub Actions ← **Actions ← آخر تشغيل ← Artifacts ← `ABUREMASRouter-unsigned-ipa`**، وتوقّعه بشهادتك.

## الملفات
| الملف | الوصف |
|---|---|
| `HuaweiClient.swift` | الاتصال بالراوتر، التوكن، تسجيل الدخول، الأوامر |
| `RouterStore.swift` | الحالة، التحديث الدوري، Keychain |
| `Formatting.swift` | التقييمات والألوان وتحويل الأرقام |
| `Views.swift` | الواجهات: الإشارة، البيانات الخام، الإعدادات |
| `project.yml` | إعداد XcodeGen |
| `.github/workflows/build.yml` | بناء الـIPA |

## الخطة الجاية
- v1.1: قفل الباندات (Select / Combine / AUTO / Force 4G) — الدالة جاهزة في `HuaweiClient.setBands`.
- v1.2: قياس البنق، وسجل الإشارة والسرعة مع رسم بياني.
