class_name Money
extends RefCounted
## Rupiah and number formatting used by every player-visible amount, in the
## player's language: English writes "Rp 2,000,000" and "2.92 kg",
## Indonesian writes "Rp 2.000.000" and "2,92 kg".


static func format_rp(amount: int) -> String:
	return "Rp %s" % group_thousands(amount)


static func group_thousands(amount: int) -> String:
	var separator := "." if TextDb.get_language() == TextDb.INDONESIAN else ","
	var digits := str(absi(amount))
	var grouped := ""
	while digits.length() > 3:
		grouped = separator + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	grouped = digits + grouped
	return ("-" + grouped) if amount < 0 else grouped


## A number with `digits` decimals and the language's decimal mark.
static func decimal(value: float, digits: int = 2) -> String:
	var text := ("%." + str(digits) + "f") % value
	return text.replace(".", ",") if TextDb.get_language() == TextDb.INDONESIAN else text


const _ID_SMALL: Array[String] = [
	"", "satu", "dua", "tiga", "empat", "lima",
	"enam", "tujuh", "delapan", "sembilan", "sepuluh", "sebelas",
]
const _EN_SMALL: Array[String] = [
	"", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
	"ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
	"seventeen", "eighteen", "nineteen",
]
const _EN_TENS: Array[String] = [
	"", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
]


## Spells an integer out in lowercase words in the active language
## (e.g. 1_950_000 -> "satu juta sembilan ratus lima puluh ribu" / "one million nine hundred fifty thousand").
static func to_words(amount: int) -> String:
	if TextDb.get_language() == TextDb.INDONESIAN:
		return _words_id(amount)
	return _words_en(amount)


static func _words_id(n: int) -> String:
	if n == 0:
		return "nol"
	if n < 0:
		return "minus " + _words_id(-n)
	if n < 12:
		return _ID_SMALL[n]
	if n < 20:
		return _ID_SMALL[n - 10] + " belas"
	if n < 100:
		var rem := n % 10
		return _ID_SMALL[n / 10] + " puluh" + ("" if rem == 0 else " " + _ID_SMALL[rem])
	if n < 200:
		var rem := n - 100
		return "seratus" + ("" if rem == 0 else " " + _words_id(rem))
	if n < 1000:
		var rem := n % 100
		return _ID_SMALL[n / 100] + " ratus" + ("" if rem == 0 else " " + _words_id(rem))
	if n < 2000:
		var rem := n - 1000
		return "seribu" + ("" if rem == 0 else " " + _words_id(rem))
	if n < 1000000:
		var rem := n % 1000
		return _words_id(n / 1000) + " ribu" + ("" if rem == 0 else " " + _words_id(rem))
	if n < 1000000000:
		var rem := n % 1000000
		return _words_id(n / 1000000) + " juta" + ("" if rem == 0 else " " + _words_id(rem))
	var rem := n % 1000000000
	return _words_id(n / 1000000000) + " miliar" + ("" if rem == 0 else " " + _words_id(rem))


static func _words_en(n: int) -> String:
	if n == 0:
		return "zero"
	if n < 0:
		return "minus " + _words_en(-n)
	if n < 20:
		return _EN_SMALL[n]
	if n < 100:
		var rem := n % 10
		return _EN_TENS[n / 10] + ("" if rem == 0 else " " + _EN_SMALL[rem])
	if n < 1000:
		var rem := n % 100
		return _EN_SMALL[n / 100] + " hundred" + ("" if rem == 0 else " " + _words_en(rem))
	if n < 1000000:
		var rem := n % 1000
		return _words_en(n / 1000) + " thousand" + ("" if rem == 0 else " " + _words_en(rem))
	if n < 1000000000:
		var rem := n % 1000000
		return _words_en(n / 1000000) + " million" + ("" if rem == 0 else " " + _words_en(rem))
	var rem := n % 1000000000
	return _words_en(n / 1000000000) + " billion" + ("" if rem == 0 else " " + _words_en(rem))
