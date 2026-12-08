#!/usr/bin/env python3
"""Makes Sahai's split training data (M11, decision record 0013).

Each example is a brain dump with its items marked, built from pools of
to-dos, people and joints, with the variety real captures have: pronouns
that refer back ("call mom and ask her about dinner" is one item), lists
that stay one item ("buy milk, eggs and bread"), things that really are
separate ("call mom and pay rent"), voice-typing full stops and capitals,
run-ons, lowercase, typos, filler ("also I need to"), and some Indian
English and Hinglish.

Output is JSON Lines, one example per line:

    {"text": "...", "items": ["...", ...], "labels": ["B", "I", "O", ...]}

`labels` has one entry per whitespace-separated word of `text`: B starts
an item, I continues it, O is a joint between items that belongs to
neither ("and", "also", "then"). `items` are the titles, tidied the way
the app tidies them.

The same seed always gives the same file, so the data is never committed:

    python -I tool/ml/make_split_data.py --count 50000 --seed 1 out.jsonl

Plain Python 3, no packages.
"""
import argparse
import json
import random
import re

# --- People -----------------------------------------------------------------

# (how the text names them, pronoun as object, pronoun as subject)
RELATIONS = [
    ('mom', 'her', 'she'), ('mum', 'her', 'she'), ('mummy', 'her', 'she'),
    ('ammi', 'her', 'she'), ('amma', 'her', 'she'), ('dad', 'him', 'he'),
    ('papa', 'him', 'he'), ('abba', 'him', 'he'), ('my sister', 'her', 'she'),
    ('my brother', 'him', 'he'), ('bhaiya', 'him', 'he'), ('didi', 'her', 'she'),
    ('my wife', 'her', 'she'), ('my husband', 'him', 'he'),
    ('grandma', 'her', 'she'), ('nani', 'her', 'she'), ('grandpa', 'him', 'he'),
    ('my uncle', 'him', 'he'), ('my aunt', 'her', 'she'), ('chachu', 'him', 'he'),
    ('my boss', 'them', 'they'), ('the landlord', 'him', 'he'),
    ('the plumber', 'him', 'he'), ('the electrician', 'him', 'he'),
    ('the doctor', 'them', 'they'), ('the dentist', 'them', 'they'),
    ('my manager', 'them', 'they'), ('the client', 'them', 'they'),
    ('the accountant', 'them', 'they'), ('the bank', 'them', 'they'),
    ('the school', 'them', 'they'), ('my friend', 'them', 'they'),
    ('the team', 'them', 'they'), ('the investors', 'them', 'they'),
    ('the contractor', 'him', 'he'), ('my teacher', 'her', 'she'),
]
NAMES = [
    ('Sameer', 'him', 'he'), ('Aslam', 'him', 'he'), ('Rahul', 'him', 'he'),
    ('Arjun', 'him', 'he'), ('Vikram', 'him', 'he'), ('Imran', 'him', 'he'),
    ('Faheem', 'him', 'he'), ('Karan', 'him', 'he'), ('Ravi', 'him', 'he'),
    ('Anil', 'him', 'he'), ('Joseph', 'him', 'he'), ('David', 'him', 'he'),
    ('Tom', 'him', 'he'), ('Ahmed', 'him', 'he'), ('Suresh', 'him', 'he'),
    ('Priya', 'her', 'she'), ('Ayesha', 'her', 'she'), ('Pooja', 'her', 'she'),
    ('Neha', 'her', 'she'), ('Fatima', 'her', 'she'), ('Sara', 'her', 'she'),
    ('Rukhsana', 'her', 'she'), ('Anjali', 'her', 'she'), ('Meera', 'her', 'she'),
    ('Divya', 'her', 'she'), ('Emma', 'her', 'she'), ('Zara', 'her', 'she'),
    ('Kavya', 'her', 'she'), ('Nisha', 'her', 'she'), ('Lakshmi', 'her', 'she'),
]


def person(rng):
    return rng.choice(RELATIONS if rng.random() < 0.55 else NAMES)


# --- To-dos -----------------------------------------------------------------

TOPICS = [
    'dinner', 'the weekend', 'the trip', 'the wedding', 'the party', 'Eid',
    'Diwali', 'the rent', 'the bill', 'the invoice', 'the contract', 'the deck',
    'the meeting', 'the report', 'the plan', 'the budget', 'the results',
    'the visa', 'the tickets', 'the flight', 'the car', 'the house',
    'the documents', 'the fees', 'the exam', 'her health', 'his birthday',
    'the order', 'the delivery', 'the refund', 'the loan', 'the EMI',
    'the appointment', 'the website', 'the launch', 'the proposal',
    'Friday', 'next week', 'tomorrow', 'the kids', 'the school trip',
]
THINGS = [
    'the rent', 'the electricity bill', 'the credit card bill', 'the phone bill',
    'the insurance', 'the school fees', 'the internet bill', 'the gas bill',
    'the maid', 'the society maintenance', 'the car EMI', 'the water bill',
    'the HDFC card', 'the SBI card', 'the property tax', 'the gym fees',
]
GROCERIES = [
    'milk', 'eggs', 'bread', 'rice', 'atta', 'dal', 'onions', 'tomatoes',
    'bananas', 'coffee', 'tea', 'sugar', 'butter', 'paneer', 'chicken', 'curd',
    'soap', 'shampoo', 'toothpaste', 'batteries', 'bulbs', 'detergent',
]
APPOINTMENTS = [
    'the dentist', 'a haircut', 'the eye test', 'the car service', 'a doctor',
    'the vet', 'the blood test', 'a table for Friday', 'the hall',
    'movie tickets', 'train tickets', 'the flight to Delhi', 'a cab',
    'the hotel in Goa', 'the physio', 'a slot at the passport office',
]
DOCS = [
    'the Q3 report', 'the pitch deck', 'the contract', 'the proposal',
    'the PR', 'the design doc', 'the budget sheet', 'the invoice',
    'the slides', 'the blog post', 'the SEO report', 'the newsletter',
    'the minutes', 'the tax return', 'the offer letter', 'the resume',
]
FIXES = [
    'the tap', 'the leaking pipe', 'the fan', 'the wifi', 'the laptop',
    'the bike', 'the door lock', 'the geyser', 'the login bug',
    'the printer', 'the AC', 'the cupboard hinge', 'the website footer',
]
ERRANDS = [
    'pick up the dry cleaning', 'return the library books',
    'collect the parcel', 'water the plants', 'take out the trash',
    'wash the car', 'clean the fridge', 'do the laundry', 'iron the shirts',
    'renew the passport', 'renew the car insurance', 'update the PAN card',
    'file the taxes', 'back up the phone', 'clear the inbox',
    'go to the gym', 'go for a run', 'walk the dog', 'feed the cat',
    'charge the power bank', 'top up the metro card', 'recharge the phone',
    'submit the expense claim', 'sign the lease', 'post the letter',
    'cancel the Netflix subscription', 'sort the old clothes',
    'plan the birthday party', 'meditate for ten minutes',
    'read two chapters', 'practise guitar', 'learn some Arabic',
]
NOTES = [
    'website launch ideas', 'gift ideas for Eid', 'books to read',
    'things to pack for Goa', 'dentist next week', 'new laptop maybe',
    'weekend plans', 'questions for the doctor', 'blog topics',
]
# Hinglish to-dos, written the way people type them.
HINGLISH = [
    'mom ko call karna', 'rent bharna hai', 'doodh lana hai',
    'bijli ka bill bharna', 'gaadi service karwani hai', 'dhobi se kapde lene hain',
    'ammi ke liye dawai lani hai', 'kal bank jaana hai', 'sabzi lani hai',
]

CONTACT_VERBS = ['call', 'phone', 'text', 'message', 'email', 'ping', 'whatsapp', 'meet', 'visit', 'see']
# What one does next with the same person: these refer back.
FOLLOW_UPS = [
    'ask {o} about {t}', 'tell {o} about {t}', 'remind {o} about {t}',
    'ask {o} if {s} needs anything', 'tell {o} I will be late',
    'check with {o} about {t}', 'ask {o} to send {t}', 'thank {o} for {t}',
    'invite {o} for {t}', 'confirm {t} with {o}', 'ask {o} for the address',
    'wish {o} happy birthday', 'tell {o} the plan', 'ask what {s} wants for {t}',
    'see if {s} is free on Friday', 'find out when {s} is coming',
]
# Lead-ins people put before the second part.
LEADS = [
    '', '', '', '', 'I need to ', 'I have to ', 'need to ', 'gotta ',
    "don't forget to ", 'remember to ', 'I should ', 'pls ', 'also need to ',
    'I want to ', 'and ',
]
FILLER_START = ['', '', '', '', '', 'I need to ', 'need to ', 'gotta ', 'remember to ', 'pls ', 'todo ', "don't forget to "]
# A heading in front of a whole capture; it stays with the first item.
HEADERS = ['Note to self:', 'Today:', 'Tomorrow:', 'Urgent -', 'Todo:', 'Reminder:', 'Tonight:', 'This week:', 'Weekend:', 'Note:']

# One verb pair sharing one object: "sweep and mop the floor" is one item.
VERB_PAIRS = [
    ('wash', 'iron'), ('read', 'sign'), ('print', 'scan'), ('clean', 'charge'),
    ('sweep', 'mop'), ('fold', 'put away'), ('review', 'approve'), ('wash', 'dry'),
    ('check', 'fix'), ('download', 'print'), ('fill', 'submit'), ('pack', 'label'),
    ('dust', 'polish'), ('test', 'deploy'), ('edit', 'publish'), ('chop', 'freeze'),
]
SHARED_OBJECTS = [
    'the form', 'the papers', 'the documents', 'the shirts', 'the room',
    'the floor', 'the car', 'the bike', 'the report', 'the vegetables',
    'the boxes', 'the curtains', 'the photos', 'the app', 'the article',
    'the uniform', 'the lease', 'the scooter', 'the shelves', 'the bedsheets',
]
# One verb on a list of objects joined by "and": still one item.
OBJECT_LISTS = [
    ('pay the', ['gas', 'water', 'phone', 'electricity', 'internet', 'cable'], 'bills'),
    ('clean the', ['kitchen', 'bathroom', 'balcony', 'bedroom', 'hall', 'garage'], ''),
    ('check the', ['tyres', 'brakes', 'oil', 'lights', 'battery', 'wipers'], ''),
    ('book', ['flights', 'a hotel', 'a cab', 'tickets', 'a guide'], 'for the trip'),
    ('renew the', ['car', 'bike', 'health', 'home'], 'insurance'),
    ('back up the', ['photos', 'contacts', 'notes', 'chats'], ''),
    ('fix the', ['door', 'window', 'tap', 'switch', 'socket'], ''),
    ('order', ['plates', 'cups', 'napkins', 'candles', 'balloons'], 'for the party'),
    ('update the', ['header', 'footer', 'menu', 'logo', 'banner'], 'on the website'),
]
# A first job and a second one on the same thing: one item.
SAME_THING = [
    ('call the clinic', 'reschedule the appointment'),
    ('order new {gadget}', 'send back the old ones'),
    ('go to the post office', 'send the parcel'), ('go to the ATM', 'withdraw cash'),
    ('take the dog to the vet', 'get its shots done'),
    ('empty the freezer', 'defrost it'), ('buy a present for {p}', 'gift-wrap it'),
    ('fetch the kids', 'take them to the park'), ('visit the bank', 'update the KYC'),
    ('stop at the chemist', "get {p}'s medicine"), ('fill the form', 'attach the photo'),
    ('book the hall', 'pay the advance for it'), ('open the parcel', 'check the item'),
    ('make the slides', 'rehearse them'), ('go to the mall', 'return the jacket'),
    ('log in to the portal', 'download the certificate'),
]
GADGETS = ['earphones', 'chargers', 'batteries', 'cables', 'socks', 'glasses']
# A sentence after a full stop that adds to the item instead of being a job.
FRAGMENTS = [
    'For {t}.', 'Before {day}.', 'By {day}.', 'About {t}.', 'At {time}.',
    'Today.', 'Tonight.', 'Urgent.', 'Hotel too.', 'Mine is broken.',
    'It expires on {day}.', 'It is leaking again.', '{S} asked twice.',
    '{S} needs it.', '{S} wants {t}.', '{S} said yes.', '{N} has the keys.',
    '{N} needs the slides.', '{S} is waiting.', 'The {g} one.',
]
DAYS = ['Monday', 'Friday', 'the weekend', 'the 5th', 'the 20th', 'tomorrow', 'next week', 'month end']
TIMES = ['5', '7 pm', '9 am', 'noon', '6:30']
# Standalone jobs that name a person: separate from a call to someone else.
NAMED_JOBS = ['tell {n} about {t}', 'ask {n} for {thing}', 'remind {n} about {t}', 'send {n} {thing}', 'invite {n} for {t}']


def plain_item(rng):
    """One to-do, as words."""
    kind = rng.random()
    if kind < 0.04:
        return rng.choice(NAMED_JOBS).format(
            n=person(rng)[0], t=rng.choice(TOPICS), thing=rng.choice(DOCS))
    if kind < 0.18:
        p = person(rng)[0]
        v = rng.choice(CONTACT_VERBS)
        tail = rng.choice(['', '', f' about {rng.choice(TOPICS)}', ' tonight', ' tomorrow', ' back'])
        return f'{v} {p}{tail}'
    if kind < 0.30:
        return f'pay {rng.choice(THINGS)}' + rng.choice(['', '', ' by Friday', ' before the 5th', ' today'])
    if kind < 0.40:
        return f'{rng.choice(["buy", "get", "order", "pick up"])} {rng.choice(GROCERIES)}'
    if kind < 0.50:
        return f'book {rng.choice(APPOINTMENTS)}'
    if kind < 0.60:
        return f'{rng.choice(["review", "finish", "send", "write", "update", "share", "print", "sign"])} {rng.choice(DOCS)}'
    if kind < 0.68:
        return f'{rng.choice(["fix", "repair", "check", "look at"])} {rng.choice(FIXES)}'
    if kind < 0.93:
        return rng.choice(ERRANDS)
    if kind < 0.97:
        return rng.choice(HINGLISH)
    return rng.choice(NOTES)


def one_item_with_and(rng):
    """An item whose own words have joints in them, so it must stay whole."""
    kind = rng.random()
    if kind < 0.30:
        return _one_item_more(rng)
    kind = 0.3 + (kind - 0.3) / 0.7  # the older kinds keep their shares
    if kind < 0.55:
        # Contact someone, then do something with them: refers back.
        name, o, s = person(rng)
        v = rng.choice(CONTACT_VERBS)
        follow = rng.choice(FOLLOW_UPS).format(o=o, s=s, t=rng.choice(TOPICS))
        lead = rng.choice(LEADS)
        joint = rng.choice([' and ', ' and ', ' and also ', ', ', ', and ', ' and then ', '. Also ', '. ', ' also ', ' & ', ' '])
        rest = f'{lead}{follow}'
        if joint == '. ':
            rest = rest[:1].upper() + rest[1:]
        return f'{v} {name}{joint}{rest}'
    if kind < 0.70:
        items = rng.sample(GROCERIES, rng.randint(2, 4))
        return f'buy {", ".join(items[:-1])} and {items[-1]}'
    if kind < 0.80:
        a, b = rng.sample(RELATIONS + NAMES, 2)
        return f'{rng.choice(CONTACT_VERBS)} {a[0]} and {b[0]}'
    if kind < 0.90:
        # Do a thing, then something to the same thing: "it", "them".
        thing = rng.choice(DOCS + FIXES)
        first = rng.choice(['finish', 'review', 'print', 'buy', 'pick up', 'collect', 'find'])
        then = rng.choice(['send it to {n}', 'share it with {n}', 'give it to {n}', 'file it', 'show it to {n}'])
        return f'{first} {thing} and {then.format(n=person(rng)[0])}'
    a = rng.choice(['email', 'call', 'message'])
    p = person(rng)
    return f'{a} {p[0]} about {rng.choice(TOPICS)} and {rng.choice(["the", "our"])} {rng.choice(["invoice", "deck", "plan", "dates"])}'


def _one_item_more(rng):
    """More one-item shapes: shared verbs, object lists, a second job on the
    same thing, and a voice-typed sentence that adds to the item."""
    kind = rng.random()
    if kind < 0.2:
        a, b = rng.choice(VERB_PAIRS)
        return f'{a} and {b} {rng.choice(SHARED_OBJECTS)}'
    if kind < 0.4:
        verb, pool, tail = rng.choice(OBJECT_LISTS)
        objs = rng.sample(pool, rng.randint(2, 3))
        listed = ', '.join(objs[:-1]) + rng.choice([' and ', ', and ']) + objs[-1]
        return f'{verb} {listed} {tail}'.strip()
    if kind < 0.6:
        first, then = rng.choice(SAME_THING)
        fill = dict(gadget=rng.choice(GADGETS), p=person(rng)[0])
        joint = rng.choice([' and ', ' and ', ' then ', ', ', ' and then ', ' '])
        return f'{first.format(**fill)}{joint}{then.format(**fill)}'
    if kind < 0.85:
        name, _, s = person(rng)
        frag = rng.choice(FRAGMENTS).format(
            t=rng.choice(TOPICS), day=rng.choice(DAYS), time=rng.choice(TIMES),
            S=s.capitalize(), N=name[:1].upper() + name[1:], g=rng.choice(['blue', 'old', 'big']))
        return f'{plain_item(rng)}. {frag}'
    # Contact someone, then a sentence about them.
    name, _, s = person(rng)
    said = rng.choice(['needs help with {t}', 'wants {t}', 'asked about {t}', 'is waiting for {t}', 'has {t}'])
    subject = rng.choice([s.capitalize(), name[:1].upper() + name[1:]])
    return f'{rng.choice(CONTACT_VERBS)} {name}. {subject} {said.format(t=rng.choice(TOPICS))}'


# Joints between separate items. A leading ',', '.' or ';' attaches to the
# word before; every other word is O.
JOINTS = [
    ' and ', ' and ', ', ', ', ', ', and ', ' also ', ' and also ', '. ', '. ',
    '. Also ', '; ', ' then ', ' and then ', ' plus ', ' oh and ', ' ', '\n',
    '\n', ' & ', ', also ', '. And ',
]


def build(rng):
    """A capture: its words with labels, and its item titles."""
    n = rng.choices([1, 2, 3, 4, 5], weights=[22, 34, 24, 13, 7])[0]
    parts = []
    for _ in range(n):
        if rng.random() < 0.32:
            parts.append(one_item_with_and(rng))
        else:
            parts.append(rng.choice(FILLER_START) + plain_item(rng))
    if rng.random() < 0.05:
        parts[0] = f'{rng.choice(HEADERS)} {parts[0]}'
    bullets = n > 1 and rng.random() < 0.08
    words, labels, items = [], [], []
    for i, part in enumerate(parts):
        item_words = part.split()
        if i > 0:
            if bullets:
                joint = '\n' + rng.choice(['- ', '* ', f'{i + 1}. '])
            else:
                joint = rng.choice(JOINTS)
            pre = joint.strip(' ')
            # Punctuation that closes the previous item.
            if pre and pre[0] in ',.;':
                words[-1] += pre[0]
                pre = pre[1:]
            if '\n' in pre:
                words.append('\n')
                labels.append('NL')
            # Every other joint word belongs to neither item.
            for w in pre.split():
                words.append(w)
                labels.append('O')
            if joint.strip() == '.':
                item_words[0] = item_words[0][:1].upper() + item_words[0][1:]
        elif bullets:
            words.append(rng.choice(['-', '*', '1.']))
            labels.append('O')
        for k, w in enumerate(item_words):
            words.append(w)
            labels.append('B' if k == 0 else 'I')
        items.append(part)
    if rng.random() < 0.4:
        words[-1] += rng.choice(['.', '', '!', '.'])
    words, labels = _vary(rng, words, labels)
    text = ''
    out_labels = []
    for w, l in zip(words, labels):
        if l == 'NL':
            text = text.rstrip(' ') + '\n'
            continue
        text += w + ' '
        out_labels.append(l)
    text = text.strip()
    return {
        'text': text,
        'items': [tidy(x) for x in _titles(text, out_labels)],
        'labels': out_labels,
    }


def _vary(rng, words, labels):
    """Casing, voice-typing capitals, and typos, as people type."""
    style = rng.random()
    out = []
    for i, w in enumerate(words):
        if labels[i] == 'NL':
            out.append(w)
            continue
        if style < 0.35:
            w = w.lower()
        elif style < 0.45 and i > 0 and rng.random() < 0.15:
            w = w[:1].upper() + w[1:]  # speech capitalising at random
        elif style < 0.50:
            w = w[:1].upper() + w[1:]  # Every Word Capitalised
        if i == 0 and style > 0.35:
            w = w[:1].upper() + w[1:]
        if rng.random() < 0.03 and len(w) > 3 and w.isalpha():
            j = rng.randrange(len(w) - 1)
            w = w[:j] + w[j + 1] + w[j] + w[j + 2:]
        out.append(w)
    return out, labels


def _titles(text, labels):
    words = text.split()
    titles, cur = [], []
    for w, l in zip(words, labels):
        if l == 'B':
            if cur:
                titles.append(' '.join(cur))
            cur = [w]
        elif l == 'I':
            cur.append(w)
    if cur:
        titles.append(' '.join(cur))
    return titles


def tidy(item):
    """As the app's `_tidy`: no trailing punctuation, "i" as "I", a capital
    first letter."""
    clean = item.strip()
    clean = re.sub(r'^(?:and|also|then|plus)\s+', '', clean, flags=re.I)
    clean = re.sub(r'[\s.,;:!]+$', '', clean)
    clean = re.sub(r'\bi\b', 'I', clean)
    return clean[:1].upper() + clean[1:]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('out')
    ap.add_argument('--count', type=int, default=50000)
    ap.add_argument('--seed', type=int, default=1)
    args = ap.parse_args()
    rng = random.Random(args.seed)
    seen = set()
    with open(args.out, 'w', encoding='utf-8', newline='\n') as f:
        while len(seen) < args.count:
            ex = build(rng)
            if ex['text'] in seen:
                continue
            seen.add(ex['text'])
            f.write(json.dumps(ex, ensure_ascii=False) + '\n')


if __name__ == '__main__':
    main()
