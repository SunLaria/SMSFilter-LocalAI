# Hebrew SMS Scam and Spam Detector

A small model that flags spam and scam SMS messages in Hebrew, designed to run on the phone so that messages never leave the device.

**Status:** working iOS and Android apps. The iOS message filter has been tried on a real iPhone; the model inside it still needs more testing on phones. The apps download model updates from `ios/Shared/` on `main` (`python model/publish.py`); nothing is ever uploaded from the phone. The full work plan (Hebrew) is the `.docx` file in the repository root.

## Goals

| Metric | Target | Current |
|---|---|---|
| Legitimate messages flagged as spam | < 1% | 3% (not met) |
| Model size | <= 1 MB | 131 KB |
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
- iPhone: `tools/collect/` reads an unencrypted local backup on Windows (tested on a synthetic backup only).
- Text files: any `.txt` file with messages.

### 2. Anonymization
`data/anonymize.py` runs locally, before any text is sent for labeling.

| Input | Output |
|---|---|
| Phone number | `<PHONE>` |
| Email address | `<EMAIL>` |
| Link | `<URL:domain>` (path and query removed, the domain is kept as a signal) |
| Any other number or code | `XX` |

Names and street addresses are **not** detected.

**Note on the current dataset:** when it was labeled, the rules masked phone numbers, numbers of 5+ digits and codes next to keywords, but left short numbers, amounts and dates. Masking of every number was added after labeling and applied to the stored data.

### 3. Deduplication
Messages that differ only in digits count as one. Messages with the same opening get the same `group_id`, so that near-duplicates are never split between training and validation.

### 4. Labeling (teacher)
`data/import_inbox.py` sends the anonymized messages in batches to Claude (Haiku), which answers `spam`, `ham` or `unsure`. `unsure` messages are excluded from training. Spam includes both scams and marketing. These labels have **not** been verified by hand.

The work plan originally called for an open model running locally. We used Claude instead.

### 5. Model (student)
`model/train.py`:
- **Features:** character n-grams (2-4) inside word boundaries, TF-IDF, 5,000 features. Character n-grams cope with Hebrew prefixes and deliberate misspellings without a tokenizer.
- **Classifier:** logistic regression (`alpha=0.1`, balanced class weights).
- **Decision:** spam only if the probability is at least 0.7. When unsure, the message is let through.

It was chosen because it is tiny, fast and easy to reimplement in Swift or Kotlin.

### 6. Export
`model/out/model.json` holds the threshold, the intercept and `[idf, weight]` per n-gram. To reproduce a prediction on a device:
1. Apply the same anonymization, then lowercase.
2. Count n-grams as scikit-learn's `char_wb` analyzer does.
3. Multiply each count by its `idf` and L2-normalize the vector.
4. `p = sigmoid(intercept + sum(weight * value))`; spam if `p >= threshold`.

This has not been ported or verified outside Python yet.

## Results

Data: 11,482 unique messages (9,136 spam, 1,480 ham, 866 unsure). Evaluation: 5-fold grouped, stratified cross-validation, probabilities averaged over 10 splits.

| Metric | Value |
|---|---|
| Recall (spam caught) | 94% (8,624 / 9,136) |
| Precision | 99.5% |
| Accuracy | 95% |
| Legitimate flagged as spam | 2.6% (39 / 1,480) |

### Limitations
- The labels come from a large model, so these numbers measure **agreement with that model**, not true accuracy.
- There is no hand-labeled test set yet.
- Most messages come from two phones, so performance for other people is likely to be lower.
- Ham is only 14% of the training data.

## Next steps
1. Build a hand-labeled test set (at least 300 ham and 200 spam) that is never used for training.
2. Review the false positives and fix wrong labels.
3. Tune the threshold and the feature count to get under 1% false positives.
4. Collect more legitimate messages from more people.
5. Port inference to iOS and measure memory and latency on a real iPhone.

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
| `model/` | training, roadmap page, made-up sample messages |
| `tools/collect/` | iPhone backup collector |
| `tests/` | anonymization tests |
| `ios/` | placeholder for the app |

## Privacy and contribution rules
- Real messages are never committed. `inbox/`, `data/raw/` and `data/messages.csv` are ignored by git.
- Collect messages only with the owner's consent, including consent for labeling by an external AI service.
- Changes go through a pull request and are read by another team member.
