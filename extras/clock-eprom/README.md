# A clock in an EPROM for the PMI-80

*Česky: [níže](#cesky), nebo v souboru `CTIMNE.txt`.*

**Version 0.4.0.** A clock showing hours, minutes and seconds as HH-MM-SS, with an alarm and a stopwatch, for a 1 KiB EPROM in the **second socket of the PMI-80**, addresses 0400h–07FFh. Nothing is typed into memory: it asks for everything on its own display.

| File | What it is |
|---|---|
| `clock-eprom-pmi80.bin` | The whole EPROM, 1024 bytes; the first byte belongs to address 0400h. |
| `clock-eprom-pmi80.hex` | The same in Intel HEX, with the addresses 0400h–07FFh. |
| `clock-eprom-pmi80-bytes.txt` | The same as a list of bytes with addresses. |
| `clock-eprom-pmi80.asm` | The source. |

SHA-256 of the `.bin`: `a004bb6b9cfb69b3b8db56f3e6d244768a941f7544ed6934cc5784c9bcd4e5eb`

## What you need

- A PMI-80 with a free second EPROM socket (on a board with the PMI-80 C monitor the socket holds its EPROM with the games; this one takes its place). The clock is timed for the PMI-80's 8080 at 10 MHz / 9.
- An EPROM of the type the board takes, 1 KiB (MHB8708, 2708), and a programmer for it.
- For the alarm, an amplifier or an active speaker on MG OUT of the tape connector K3: signal on pin 3, ground on pin 2.

The monitor does not matter: the clock calls nothing of it. All it needs from a monitor is a way to start a program at 0400h.

## Programming the EPROM

Use the `.bin` if the programmer counts addresses from zero: byte 000h of the file is address 0400h of the computer. The `.hex` carries the computer's addresses; if the programmer takes them as addresses in the chip, set an offset of −0400h.

The last twelve bytes, 07F4h–07FFh, are the signature `Wolf2026v040`.

## Setting and starting

Start it with `EX 0400 =` (in another monitor: its command that runs a program from an address). Then it asks one thing:

| On the display | What to do |
|---|---|
| `CAS` for a second, then `00-00-00` | The time ("čas"). Type six digits, HHMMSS, and press `=`: the clock is set to that time and starts at that very moment. |

- **Typing.** Digits go in from the left. The place being typed shows an underscore in turns with its digit. After the last place comes the first again, so a mistake is corrected by typing on. Only 0–9 are taken.
- **A time that cannot be,** such as 25-00-00 or 12-60-00, shows `Err` for a second and is asked for again, typed from the first digit. While `Err` is shown (a second, or until a key is pressed) the clock stands: if you then leave with `M` instead of setting a time, the clock is behind by that moment.
- **An exact start.** Type a time a little ahead and press `=` at the moment that time comes. The time typed stays on the display while you wait.
- **Leaving with `M`.** This screen is the same as the one `M` shows while the clock runs (see "The time" below). Press `M` instead of `=` and the clock shows the time it offered, counted on from the start of the program. That is useful after `RE`: the clock goes on from the time at which it was stopped, so it is behind by the time it stood.
- **Stopping.** `RE`. The time, the correction and the alarm stay in RAM while the board is on: the next `EX 0400 =` offers the time at which the clock was stopped; the correction used last and the alarm stay in use. After power on it offers `00-00-00` and uses the correction in the EPROM.

## While it runs

| Key | What it does |
|---|---|
| `M` | The time: set the clock again. |
| `A` or `B` | The alarm (`A` as "alarm", `B` as "budík"). |
| `C` | The correction. |
| `S` | The stopwatch ("stopky"), and back to the clock. |

Other keys do nothing. No key disturbs the clock, whether pressed or held: every second takes exactly as long as it would untouched.

**The time.** `M` shows the time to set, as at the start, beginning with the time of the moment `M` was pressed. It stands on the display, and the clock goes on behind it.

- Type the digits as when starting: six, HHMMSS.
- `=` sets the clock to the typed time and starts it from that moment.
- `M` once more returns to the clock without changing anything.
- Until `=` is pressed, the clock, the alarm and the stopwatch go on undisturbed, and the seconds keep their exact length. So the clock can be set again without `RE` and `EX 0400 =`.
- A time that cannot be shows `Err`, as at the start.

**The alarm.** `A` or `B` shows its time as `07-30-bUd`. Type four digits, HHMM, as when setting the clock.

- `=` sets the alarm and turns it **on**. With the time as it is, `A` (or `B`) and `=` just turn it on.
- `A` or `B` once more turns it **off**.
- While the alarm is on, the top right segment of the last digit is lit, beside the seconds.
- At its time the clock beeps on MG OUT for two minutes, or until any key is pressed. That key does nothing else. The alarm stays on for the next day.
- The time of the alarm is not checked: one that cannot be, such as 25-00, never comes.
- While it beeps, the middle segments of the digits are dark in the rhythm of the beeps: the same output drives them and the sound.

**The stopwatch.** `S` shows it as minutes, seconds and hundredths, `00-00-00`.

- `=` starts and stops it. Stopped, it keeps its value; `=` goes on from there.
- `0` clears it and stops it.
- `S` returns to the clock. The stopwatch goes on meanwhile, and the clock goes on behind the stopwatch.
- It counts to 99 minutes 59.99 seconds and then goes on from zero.

**The correction.** `C` shows the one in use as `50-00-CAL`. Type four digits, as for the alarm's time: from the left, an underscore at the place being typed, the first place again after the last, only 0–9.

- Each digit typed is in use at once: the clock counts with it from the next second on.
- `=` returns to the clock.
- The clock, the alarm and the stopwatch go on meanwhile, and the seconds keep their exact length. So the correction can be tuned without stopping the clock and setting the time again.
- What the number means is in the chapter "The correction" below.

## The correction

No crystal is exactly 10 MHz, and an old one can be off by a few hundred millionths: then the clock gains or loses some seconds a day. The correction makes up for that. It reads as a number with two decimals: `50-00` is 50.00.

- **50.00** corrects nothing.
- **Above 50** slows the clock down, for a board on which it gains.
- **Below 50** speeds it up, for a board on which it loses.

The difference from 50 is in seconds a day, so the correction is **50 plus the seconds a day the clock gains** (minus the seconds it loses). It can go from 00.00 to 99.99.

To work it out:

1. Start the clock with `50-00` (that is what an unchanged EPROM uses; check with `C`), set by an accurate clock, on the exact second.
2. Let it run for a few days, the longer the better, with the board where it usually stands.
3. Compare it with the accurate clock. Divide the seconds it is ahead (or behind) by the days it ran: that is what it gains (or loses) a day.
4. Add what it gains a day to the correction, or subtract what it loses, and press `C` while the clock runs and type the result in. No restart is needed.

An example: the clock is 163 seconds ahead after 7.83 days. 163 ÷ 7.83 = 20.81 seconds a day; 50 + 20.81 = 70.81; the correction is `70-81`. If it then still gains 1.2 seconds in 4 days, that is 0.30 a day more: `71-11`.

The crystal's frequency moves a little with its temperature, so measure with the board running in its usual place for at least an hour beforehand.

**The correction in the EPROM.** The correction typed after `C` stays in use until the board is switched off, also across `RE` and a new start. The one used after power on is two bytes at **0403h and 0404h** (bytes 3 and 4 of the `.bin`), as it reads: `50 00` in the files here. Once you know your board's correction, change these two bytes before programming the EPROM: in the programmer's editor, or in the source (`CORR: DB 50h,00h`). For the example above they would be `70 81`.

## Memory it uses

RAM 1F00h–1F2Bh (the display, variables, the time at 1F22h–1F24h), two single bytes at 1F33h and 1F3Bh, and the stack below 1FC0h. The rest of the RAM is left alone.

## How it keeps time with keys in use

A second is a hundred rounds of the main loop, about 10 ms each. Every round is exactly as long as every other, whatever is shown and whatever is pressed: the scan of the display and the keys, the stopwatch and the picture are written without conditional jumps, and each way through the handling of a key ends in a wait that makes it as long as the longest. A hundredth of the stopwatch is one round, so it is as exact as the clock.

## Author and licence

Matěj "Wolf" Holyszewski, 2026; written with the help of AI. GPL-3.0-or-later. The clock is a part of the extras of the emulator Wolf80, where it can also be tried as a custom ROM: https://github.com/Holyszewski/Wolf80

---

<a id="cesky"></a>

# Hodiny do EPROM pro PMI-80

**Verze 0.4.0.** Hodiny, které ukazují hodiny, minuty a sekundy jako HH-MM-SS, s budíkem a stopkami, pro 1KiB EPROM ve **druhé patici PMI-80**, adresy 0400h–07FFh. Nic se neťuká do paměti: na všechno se zeptají na vlastním displeji.

| Soubor | Co to je |
|---|---|
| `clock-eprom-pmi80.bin` | Celá EPROM, 1024 bajtů; první bajt patří na adresu 0400h. |
| `clock-eprom-pmi80.hex` | Totéž ve formátu Intel HEX, s adresami 0400h–07FFh. |
| `clock-eprom-pmi80-bytes.txt` | Totéž jako výpis bajtů s adresami. |
| `clock-eprom-pmi80.asm` | Zdrojový text. |

SHA-256 souboru `.bin`: `a004bb6b9cfb69b3b8db56f3e6d244768a941f7544ed6934cc5784c9bcd4e5eb`

## Co je potřeba

- PMI-80 s volnou druhou paticí pro EPROM (na desce s monitorem PMI-80 C je v ní EPROM s hrami; tahle přijde na její místo). Hodiny jsou časované pro PMI-80 s procesorem 8080 na 10 MHz / 9.
- EPROM typu, který deska bere, 1 KiB (MHB8708, 2708), a programátor.
- Pro budík zesilovač nebo aktivní reproduktor na výstupu MG OUT magnetofonového konektoru K3: signál na špičce 3, zem na špičce 2.

Na monitoru nezáleží: hodiny z něj nic nevolají. Od monitoru potřebují jen to, aby uměl spustit program od adresy 0400h.

## Programování EPROM

Použij `.bin`, pokud programátor počítá adresy od nuly: bajt 000h souboru je adresa 0400h počítače. Soubor `.hex` nese adresy počítače; pokud je programátor bere jako adresy v čipu, nastav posun −0400h.

Posledních dvanáct bajtů, 07F4h–07FFh, je podpis `Wolf2026v040`.

## Nastavení a spuštění

Spusť je příkazem `EX 0400 =` (v jiném monitoru jeho příkazem pro spuštění programu od adresy). Pak se zeptají na jednu věc:

| Na displeji | Co udělat |
|---|---|
| na sekundu `CAS`, pak `00-00-00` | Čas. Naťukej šest číslic, HHMMSS, a stiskni `=`: hodiny se nastaví na ten čas a rozběhnou se právě v tom okamžiku. |

- **Psaní.** Číslice se zadávají zleva. Na místě, které se právě píše, se střídá podtržítko s číslicí. Po posledním místě přijde zase první, takže chybu opravíš tím, že píšeš dál. Berou se jen číslice 0–9.
- **Čas, který nemůže být,** například 25-00-00 nebo 12-60-00, ukáže na sekundu `Err` a hodiny se zeptají znovu, od první číslice. Dokud je `Err` vidět (sekundu, nebo do stisku klávesy), hodiny stojí: když pak odejdeš klávesou `M` místo nastavení času, hodiny jdou o tu chvíli pozadu.
- **Přesný start.** Naťukej čas o chvilku napřed a stiskni `=` ve chvíli, kdy ten čas nastane. Naťukaný čas zůstává při čekání na displeji.
- **Odchod klávesou `M`.** Tahle obrazovka je stejná jako ta, kterou ukáže `M` za běhu hodin (viz „Čas“ níže). Stiskni `M` místo `=` a hodiny ukážou čas, který nabízely, dopočítaný od startu programu. Hodí se po `RE`: hodiny pokračují od času, ve kterém byly zastaveny, takže jsou pozadu o dobu, kdy stály.
- **Zastavení.** `RE`. Čas, korekce i budík zůstávají v RAM, dokud je deska zapnutá: další `EX 0400 =` nabídne čas, ve kterém byly hodiny zastaveny; naposledy použitá korekce a budík zůstávají v platnosti. Po zapnutí napájení nabídnou `00-00-00` a použijí korekci z EPROM.

## Za běhu

| Klávesa | Co dělá |
|---|---|
| `M` | Čas: nové nastavení hodin. |
| `A` nebo `B` | Budík (`A` jako „alarm“, `B` jako „budík“). |
| `C` | Korekce. |
| `S` | Stopky, a zpět na hodiny. |

Ostatní klávesy nedělají nic. Žádná klávesa hodiny neruší, ať je stisknutá krátce, nebo držená: každá sekunda trvá přesně stejně, jako kdyby ses jich nedotkl.

**Čas.** `M` ukáže čas k nastavení, jako při spuštění, a začne časem okamžiku, kdy byla stisknuta. Ten stojí na displeji a hodiny běží dál za ním.

- Číslice naťukej jako při spuštění: šest, HHMMSS.
- `=` nastaví hodiny na naťukaný čas a rozběhne je od tohoto okamžiku.
- Další stisk `M` se vrátí na hodiny beze změny.
- Dokud nestiskneš `=`, hodiny, budík i stopky běží nerušeně dál a sekundy mají přesnou délku. Hodiny tak můžeš nastavit znovu bez `RE` a `EX 0400 =`.
- Čas, který nemůže být, ukáže `Err`, jako při spuštění.

**Budík.** `A` nebo `B` ukáže jeho čas jako `07-30-bUd`. Naťukej čtyři číslice, HHMM, stejně jako při nastavení hodin.

- `=` budík nastaví a **zapne**. Když čas neměníš, `A` (nebo `B`) a `=` ho jen zapnou.
- Další stisk `A` nebo `B` ho **vypne**.
- Když je budík zapnutý, svítí vpravo nahoře segment poslední číslice, vedle sekund.
- Ve svůj čas hodiny pípají na výstupu MG OUT, dvě minuty nebo do stisku libovolné klávesy. Ta klávesa nic jiného neudělá. Budík zůstane zapnutý i na další den.
- Čas budíku se nekontroluje: čas, který nemůže být, například 25-00, nikdy nenastane.
- Při pípání pohasínají v rytmu pípání prostřední segmenty číslic: stejný výstup řídí je i zvuk.

**Stopky.** `S` je ukáže jako minuty, sekundy a setiny, `00-00-00`.

- `=` je spouští a zastavuje. Zastavené si drží hodnotu; `=` pokračuje od ní.
- `0` je vynuluje a zastaví.
- `S` se vrátí na hodiny. Stopky mezitím běží dál a hodiny běží dál za stopkami.
- Počítají do 99 minut 59,99 sekundy a pak pokračují od nuly.

**Korekce.** `C` ukáže tu, která se používá, jako `50-00-CAL`. Naťukej čtyři číslice, stejně jako čas budíku: zleva, na místě, které se píše, podtržítko, po posledním místě zase první, jen 0–9.

- Každá naťukaná číslice platí hned: hodiny s ní počítají od další sekundy.
- `=` se vrátí na hodiny.
- Hodiny, budík i stopky mezitím běží dál a sekundy mají přesnou délku. Korekci tak můžeš ladit, aniž bys hodiny zastavoval a znovu nastavoval čas.
- Co číslo znamená, je v kapitole „Korekce“ níže.

## Korekce

Žádný krystal nemá přesně 10 MHz a starý může být vedle o pár set miliontin: hodiny se pak za den o několik sekund předběhnou nebo zpozdí. Korekce to vyrovnává. Čte se jako číslo se dvěma desetinnými místy: `50-00` je 50,00.

- **50,00** neopravuje nic.
- **Nad 50** hodiny zpomaluje, pro desku, na které se předbíhají.
- **Pod 50** hodiny zrychluje, pro desku, na které se zpožďují.

Rozdíl od 50 je v sekundách za den, takže korekce je **50 plus počet sekund, o které se hodiny za den předběhnou** (minus počet sekund, o které se zpozdí). Může být od 00,00 do 99,99.

Jak ji zjistit:

1. Spusť hodiny s `50-00` (tu používá nezměněná EPROM; ověř klávesou `C`), nastavené podle přesných hodin, přesně na sekundu.
2. Nech je běžet několik dní, čím déle, tím lépe. Deska ať stojí tam, kde obvykle.
3. Porovnej je s přesnými hodinami. Vyděl sekundy, o které jsou napřed (nebo pozadu), počtem dní běhu: tolik se za den předběhnou (nebo zpozdí).
4. Přičti ke korekci to, o co se za den předběhnou, nebo odečti to, o co se zpozdí, a za běhu hodin stiskni `C` a výsledek naťukej. Nové spuštění není potřeba.

Příklad: hodiny jsou po 7,83 dne o 163 sekund napřed. 163 ÷ 7,83 = 20,81 sekundy za den; 50 + 20,81 = 70,81; korekce je `70-81`. Když se pak ještě za 4 dny předběhnou o 1,2 sekundy, je to dalších 0,30 za den: `71-11`.

Kmitočet krystalu se trochu mění s teplotou, takže měř s deskou, která už aspoň hodinu běží na svém obvyklém místě.

**Korekce v EPROM.** Korekce naťukaná po `C` zůstává v platnosti, dokud desku nevypneš, i přes `RE` a nové spuštění. Ta, kterou hodiny použijí po zapnutí napájení, jsou dva bajty na adresách **0403h a 0404h** (bajty 3 a 4 souboru `.bin`), tak jak se čte: v souborech zde `50 00`. Až budeš znát korekci své desky, změň tyto dva bajty před programováním EPROM: v editoru programátoru, nebo ve zdrojovém textu (`CORR: DB 50h,00h`). Pro příklad výše by to bylo `70 81`.

## Využitá paměť

RAM 1F00h–1F2Bh (displej, proměnné, čas na 1F22h–1F24h), dva samostatné bajty na 1F33h a 1F3Bh a zásobník pod 1FC0h. Zbytek RAM zůstává nedotčený.

## Jak drží čas i při mačkání kláves

Sekunda je sto průchodů hlavní smyčkou, každý asi 10 ms. Každý průchod trvá přesně stejně jako všechny ostatní, ať se ukazuje cokoli a mačká cokoli: obsluha displeje a kláves, stopky i obraz jsou napsané bez podmíněných skoků a každá cesta obsluhou klávesy končí čekáním, které ji dorovná na délku té nejdelší. Setina stopek je jeden průchod, takže stopky jsou stejně přesné jako hodiny.

## Autor a licence

Matěj „Wolf“ Holyszewski, 2026; napsáno s pomocí AI. GPL-3.0-or-later. Hodiny jsou součástí doplňků (extras) emulátoru Wolf80, ve kterém se dají vyzkoušet i jako vlastní ROM: https://github.com/Holyszewski/Wolf80
