# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name InstanceSize
extends RefCounted
## How large a body that stands for a machine is drawn, from the machine's size: its vcpus,
## as the feed says them, else as its instance type's name does (`8xlarge` is 32). The measure
## is compressed, so a large machine reads as large beside a small one without burying it: a
## body's size is its kind's own size times factor(), which grows by the logarithm of the
## vcpus, from the factor of LEAST vcpus (and of anything smaller) to SPREAD times that at
## MOST vcpus (and anything larger). A machine of NORMAL vcpus is drawn at its kind's own size
## (factor 1), and so is a body whose machine the feed does not size: never a guess. Pure.

## How many times larger the largest machine is drawn than the smallest: the one number to
## turn for more or less difference between the sizes.
const SPREAD := 2.2
## The vcpus the scale runs between, and the vcpus drawn at a kind's own size.
const LEAST := 8
const MOST := 128
const NORMAL := 16
## The vcpus of a bare-metal type whose name says no size (`r8g.metal`).
const METAL := 96
## The most the server's body grows: its dial and its hub stand around it by its radius and
## keep inside the evaluations' first lane.
const SUN_MOST := 1.09
## What a size word that is not a multiple of `xlarge` stands for.
const WORDS := {"nano": 2, "micro": 2, "small": 2, "medium": 2, "large": 2, "xlarge": 4}


## The factor a body of `vcpus` is drawn at (1 for 0 or less: not known).
static func factor(vcpus: int) -> float:
	if vcpus <= 0:
		return 1.0
	var span := log(float(MOST) / LEAST)
	return pow(SPREAD, (log(float(clampi(vcpus, LEAST, MOST))) - log(float(NORMAL))) / span)


## The smallest and the largest factor.
static func least() -> float:
	return factor(LEAST)


static func most() -> float:
	return factor(MOST)


## The vcpus of a machine: `known` when the feed says them, else what the type's name says (0
## when it says nothing: a name without a size word, or no name).
static func vcpus_of(type: String, known: int = 0) -> int:
	if known > 0:
		return known
	if not "." in type:
		return 0
	var word := type.get_slice(".", 1).to_lower()
	if word.begins_with("metal"):
		var times := word.trim_prefix("metal").trim_prefix("-").trim_suffix("xl").to_int()
		return times * 4 if times > 0 else METAL
	if WORDS.has(word):
		return WORDS[word]
	if word.ends_with("xlarge"):
		var times := word.trim_suffix("xlarge").to_int()
		return times * 4 if times > 0 else 0
	return 0


## factor() of a machine by its type and the vcpus the feed says (0 for none).
static func of(type: String, known: int = 0) -> float:
	return factor(vcpus_of(type, known))


## The same for the server's body (see SUN_MOST).
static func of_sun(type: String, known: int = 0) -> float:
	return minf(of(type, known), SUN_MOST)
