# SMSFilter-LocalAI

A small local AI model that flags spam and scam in **Israeli SMS messages** (mostly Hebrew). It was trained on real Israeli messages: Israeli spam and scams (ads, impersonation, donation requests, political messages) alongside legitimate ones. It runs on the phone, so messages never leave the device.

**Status:** a working prototype for iOS and Android. An early version of the iOS filter ran on a real iPhone; the current model and settings screens are tested only in CI and still need to be checked on phones. The apps download model updates from `ios/Shared/` on `main` (`python model/publish.py`); nothing is ever uploaded from the phone.

## The apps

| iPhone | iPhone: destinations | Android: update available | Android: after updating | Android: spam alert |
|---|---|---|---|---|
| <img src="docs/screenshots/ios.png" width="200"> | <img src="docs/screenshots/ios-destinations.png" width="200"> | <img src="docs/screenshots/android-update.png" width="200"> | <img src="docs/screenshots/android.png" width="200"> | <img src="docs/screenshots/android-alert.png" width="200"> |

On the iPhone all spam goes to Junk by default. The app can instead sort messages into folders, and each folder can be sent to Junk. Changing this needs an install that provides a shared app group.

Screenshots from the iOS simulator and the Android emulator in CI. On every Android build the emulator installs an old model, updates it from this repository, checks that the downloaded file is identical to the published one, and then receives a legitimate SMS and a spam SMS.

## Install

Both builds are produced by GitHub Actions: open the latest run of *iOS build* or *Android build* and download its artifact.

**iPhone** (iOS 16 or later): sideload `SmsFilter.ipa`, then in Settings open Messages, Unknown & Spam, and choose "חוסם ספאם". Only SMS from senders that are not in your contacts is filtered. An install through AltStore or SideStore provides the shared app group that model updates and the folder settings need. Without it (for example with iloader) filtering still works with the built-in model, and all spam goes to Junk.

**Android:** install `app-debug.apk` and allow SMS and notifications. Only the default messaging app can move messages, so this app shows a warning notification for a suspicious message.

## Goals

| Metric | Target | Current |
|---|---|---|
| Legitimate messages flagged as spam | < 1% | 0.58% (measured against the teacher's labels) |
| Model size | <= 1 MB | 469 KB |
| Peak memory in the iOS filter extension | <= 10 MB | not measured |
| Decision time per message | <= 50 ms | not measured |

The main research question: how small can a Hebrew spam detector be and still work well?

## Pipeline

```
SMS backups / pasted text  ->  local anonymization  ->  deduplication
   ->  labeling by a large model (teacher)  ->  small model training (student)  ->  evaluation
```

### 1. Collection
- Android: XML exports from the *SMS Backup & Restore* app. Only received messages from senders that are not in the contacts are imported.
- Text files: any `.txt` file with messages.

### 2. Anonymization
`data/anonymize.py` runs locally.

| Input | Output |
|---|---|
| Phone number | `<PHONE>` |
| Email address | `<EMAIL>` |
| Link | `<URL:domain>` (path and query removed, the domain is kept as a signal) |
| Any other number or code | `XX` |

Names and street addresses are **not** detected.

### 3. Deduplication
Messages that differ only in digits count as one. Messages with the same opening get the same `group_id`, so that near-duplicates are never split between training and validation.

### 4. Labeling (teacher)
`data/import_inbox.py` sends the anonymized messages in batches to Claude (Haiku), which answers `spam`, `ham` or `unsure`. `unsure` messages are excluded from training. Spam includes both scams and marketing. These labels have **not** been verified by hand.

The work plan originally called for an open model running locally. We used Claude instead.

### 5. Model (student)
`model/train.py`:
- **Features:** character n-grams (2-4) inside word boundaries, TF-IDF, 30,000 features. Character n-grams cope with Hebrew prefixes and deliberate misspellings without a tokenizer.
- **Classifier:** logistic regression (`alpha=0.1`, balanced class weights).
- **Decision:** spam only if the probability is at least 0.9. When unsure, the message is let through.

It was chosen because it is tiny, fast and easy to reimplement in Swift or Kotlin.

### 6. Export
`model/export.py` writes `ios/Shared/model.bin`, used by both apps: a small binary file with the threshold, the intercept and, per n-gram, a hash, an idf and a weight. The same computation is written in Swift and in Kotlin, and CI checks that both give the Python results on a set of made-up messages.

## Results

Data: 18,407 unique messages (15,837 spam, 2,147 ham, 423 unsure). The hand-labeled messages and their near-duplicates are kept out of training, which leaves 17,882. Evaluation: 5-fold grouped, stratified cross-validation, probabilities averaged over 10 splits.

| Metric | Value |
|---|---|
| Recall (share of spam that is caught) | 93% (14,652 / 15,802) |
| Precision (share of flagged messages that are spam) | 99.9% (14,652 / 14,664) |
| Accuracy | 93.5% |
| Legitimate flagged as spam | 0.58% (12 / 2,080) |
| Hand-labeled test: spam caught | 22 / 33 |
| Hand-labeled test: legitimate flagged | 0 / 7 |

### Model size against accuracy
![Spam caught and legitimate messages flagged, by model size](docs/size-vs-accuracy.svg)

`python model/size_chart.py` (3 splits per point, so the numbers differ slightly from the table).

### More data helps
![Spam caught and legitimate messages flagged, by number of training messages](docs/data-vs-accuracy.svg)

| Training messages | Spam caught | Legitimate flagged |
|---|---|---|
| ~1,800 | 85.5% | 0.72% |
| ~3,600 | 88.4% | 0.58% |
| ~7,200 | 91.3% | 0.62% |
| ~14,300 | 92.6% | 0.48% |

One 5-fold split per row.

### Limitations
- The labels come from a large model, so the cross-validation numbers measure **agreement with that model**, not true accuracy.
- The hand-labeled test set is tiny (40 messages) and was labeled before the current definition of spam.
- Most messages come from a few phones, so performance for other people is likely to be lower.
- Ham is only 12% of the data.

## Next steps
1. Grow the hand-labeled test set to at least 300 ham and 200 spam.
2. Review the false positives and fix wrong labels.
3. Collect more legitimate messages from more people.
4. Measure memory and decision time on a real iPhone.

## Getting started

Requires Python 3 on Windows. Labeling also needs the `claude` command line tool.

```
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
python -m unittest discover -s tests
python model/train.py --data model/sample_messages.csv
```

To work with real data, put files in `inbox/`, then:

```
python data/import_inbox.py
python model/train.py
```

Each training run on real data also updates `model/history.csv` and the progress page `model/out/roadmap.html`.

## Layout

| Path | Content |
|---|---|
| `data/` | anonymization, import and labeling, labeling guide (`LABELING.md`), made-up `preview.csv` |
| `model/` | training, export, publishing, charts, made-up sample messages |
| `docs/` | screenshots and charts |
| `tests/` | anonymization tests |
| `ios/` | iPhone app and message filter extension |
| `android/` | Android app |

## Privacy and contribution rules
- Real messages are never committed. `inbox/`, `data/raw/`, `data/messages.csv` and `data/test.csv` are ignored by git.
- Collect messages only with the owner's consent, including consent for labeling by an external AI service.
- Changes go through a pull request and are read by another team member.
