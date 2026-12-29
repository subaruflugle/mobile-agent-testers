# mobile-agent-testers

Testers أوتوماتيك لتطبيقات الأندرويد بتاعي: كل tester بياخد التطبيق، يفتحه على محاكي أندرويد، ويستخدمه زي مستخدم جديد — وبيرجع تقرير بالمشاكل ومعاه سكرين شوتس.

الريبو: `subaruflugle/mobile-agent-testers`. الأداة نفسها مبنية على مشروع مفتوح المصدر برخصة MIT، ونص الرخصة والحقوق زي ما هما في `LICENSE` و`NOTICE`.

## بيعمل إيه

- يبني APK من ريبو التطبيق (أو ياخد APK جاهز) على GitHub Actions، من غير ما يلمس الريبو نفسه.
- يدّي كل persona محاكي أندرويد لوحده، بمقاس خط ولغة وثيم مختلفين: عربي RTL، تكبير 200%، تابلت، عمى ألوان، نت ضعيف، وأجهزة قديمة.
- الـ agent بيفتح التطبيق ويجرّبه من غير أي سكربت مكتوب، وبيوصل تقرير بسكرين شوتس مرقّمة لكل خطوة.
- التطبيق اللي بيتجرّب بيتعامل كـ untrusted: الـ agent مالوش غير أوامر الـ adb والسكربتس بتاعة التقرير، والنتايج بتتشفّر بالمفتاح العام قبل ما تطلع من الـ runner.

## الإعداد اللي عندي

- الريبو public، فدقايق Actions مجانية.
- الموديل: Gemini (مجاني) — `model=gemini:gemini-3.5-flash-lite` و`llm_base_url` فاضي، والمفتاح في secret اسمه `GEMINI_API_KEY`.
  - `gemini-2.5-flash` اللي في الدوكس اتقفل للحسابات الجديدة (404)، و`gemini-3.5-flash` بيرجّع 503 مع الـ CLI، و`gemini-3.8-flash` سقفه في الـ free tier 20 طلب في اليوم بس (مش كفاية لـ persona واحدة)، فالمستخدم `gemini-3.5-flash-lite`.
  - الـ free tier بيقف عند حدود الدقيقة كمان (250 ألف توكن input في الدقيقة)، فالـ run ممكن يخلص تقريره ويقف في آخر خطوة.
- `ARTIFACT_PASSPHRASE` في الـ secrets، والمفتاح العام `results_public.pem` في الريبو. المفتاح الخاص **مش** في الريبو وهو اللي بيفك التقرير.
- لو ريبو التطبيق private، محتاج secret اسمه `SOURCE_REPO_TOKEN` بتوكن يقدر يقرا الـ contents بتاعته (read-only كفاية).

## إزاي بشغّله

```bash
gh workflow run agent-testers.yml \
  -f source_repo=subaruflugle/AOMDWN \
  -f app_dir=. \
  -f app_id=com.aomdwn.browser \
  -f android_personas=layla \
  -f ios_personas=none \
  -f model=gemini:gemini-3.5-flash-lite
```

`app_dir` هو مكان المشروع جوه ريبو التطبيق، و`app_id` هو الـ package. لو المشروع مالوش Gradle wrapper، بيتحط أمر بناء في `android_build` ومسار الـ APK في `apk_path`.

بعد ما الـ run يخلص:

```bash
bash scripts/collect.sh <run_id>
```

بينزّل الـ artifacts ويفكها في `runs/<run_id>/` ويكتب `SUMMARY.md`.

## الـ personas

10 أندرويد جاهزين في `personas.json`: `anna`, `malik`, `layla` (عربي ar-EG), `kenji`, `grace` (خط 200%), `lucia` (تابلت), `ravi`, `olga`, `felipe` (عمى ألوان), `mehmet`. فيه كمان personas للـ iOS (محتاجة macOS runners) وللمتصفح على الموبايل.

## قراءة التقرير

- `SUMMARY.md`: جدول بكل الـ findings، مين لقاها، وفي أي شاشة.
- `runs/<run_id>/<persona>/results/`: تقرير الـ persona، السكرين شوتس، والـ trace بتاع المسار.
- الـ agent مش حتمي: ممكن يغلط أو يفوّت. افتح السكرين شوتس قبل ما تعتبر أي finding bug، ومتخليش الـ run blocking في أي pipeline.

## الملفات

| الملف | إيه فيه |
|---|---|
| `personas.json` | الأجهزة واللغات والظروف اللي كل tester بيشتغل بيها |
| `.github/workflows/agent-testers.yml` | الـ workflow اللي بيبني ويشغّل الـ testers |
| `scripts/` | البناء، تشغيل الـ agent، تشفير النتايج، وفكها (`collect.sh`) |
| `briefs/` | briefs جاهزة: explore، improve، reproduce، map |
| `docs/configuration.md` | كل الـ inputs بتاعة الـ workflow |
| `docs/cheaper-models.md` | موديلات أرخص وطرق توفير |

## الرخصة

MIT. نص الرخصة والحقوق في `LICENSE`، والإشعار في `NOTICE` — سيبهم زي ما هما.
