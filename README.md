# Omarchy Water Reminder — `daniarsyah.water`

A bar-widget plugin for the [Omarchy](https://omarchy.org) shell that reminds you to drink water on a timer: a countdown with progress track in the bar, a details popup with a daily glass tracker, and visual + spoken notifications when a drink is due, recorded, or the daily goal is reached. Spoken notifications follow the widget's own language setting (`system` / `id` / `en`).

![Popup](images/popup.png)

![Bar](images/bar.png)

## Fitur

- Hitung mundur di bar: ikon gelas berwarna aksen tema + sisa waktu (`60 mnt`; di bawah 10 menit menjadi `9:41`), dengan track progres tipis yang terisi sesuai waktu yang berlalu.
- Jatuh tempo: widget berubah oranye (“Minum!” / “Drink!”), mengirim notifikasi visual, dan membacakan pengingat dengan suara.
- Popup detail (klik kiri): ikon besar, hitung mundur, progress bar, tracker gelas hari ini (gelas terisi sesuai catatan), jumlah vs target, waktu terakhir minum, dan tombol “Sudah minum”.
- Klik kanan pada widget langsung mencatat sudah minum. Setiap pencatatan dibalas konfirmasi suara: “Minum tercatat. Pengingat berikutnya dalam 60 menit.” Kalimat khusus dibunyikan saat target harian tercapai.
- Menghitung waktu nyata: waktu laptop tidur/suspend ikut terhitung, bukan membeku. Counter gelas reset saat berganti hari.
- Bahasa per widget: `system` (mengikuti Setup > Region > Language), `id`, atau `en` — termasuk untuk suara.
- Warna mengikuti tema Omarchy yang aktif (`accent`, `urgent`, `popups`), sehingga tampilannya ikut berubah bersama tema.

## Persyaratan

- Omarchy dengan shell Quickshell yang mendukung plugin `bar-widget`.
- `git` untuk memasang lewat `omarchy plugin add` / clone manual.
- Suara (opsional): salah satu dari model suara Omarchy (`omarchy models use best voice`), `espeak-ng`/`espeak` yang terpasang, atau `uv` (`uvx`) + `pw-play` + koneksi internet untuk TTS `edge-tts`. Tanpa ketiganya, widget hanya memberi notifikasi visual.

## Cara pasang

### Cara resmi Omarchy (disarankan)

```bash
omarchy plugin add https://github.com/natedekaka/omarchy-water-reminder.git --enable --yes
```

Perintah ini men-clone repo ke `~/.config/omarchy/plugins/daniarsyah.water` lalu menaruh widget di section kanan bar (sesuai `defaultSection` pada manifest). Bila widget belum muncul, restart shell:

```bash
omarchy-restart-shell
```

### Manual dengan git clone

```bash
git clone https://github.com/natedekaka/omarchy-water-reminder.git ~/.config/omarchy/plugins/daniarsyah.water
omarchy plugin validate ~/.config/omarchy/plugins/daniarsyah.water
omarchy bar put daniarsyah.water --section right
omarchy-restart-shell   # bila widget belum muncul
```

Nama folder tujuan harus `daniarsyah.water`, mengikuti `id` pada `manifest.json`.

Setelah terpasang, aktifkan Bahasa Indonesia bila diinginkan (default mengikuti bahasa shell):

```bash
omarchy bar set daniarsyah.water language id
```

### Memperbarui

```bash
omarchy plugin update daniarsyah.water
```

## Cara menggunakan

### Interaksi

| Aksi | Hasil |
| --- | --- |
| Klik kiri widget | Buka/tutup popup detail |
| Klik kanan widget | Catat sudah minum: timer diulang dari sekarang, +1 gelas hari ini, konfirmasi suara |
| Tombol “Sudah minum” di popup | Sama seperti klik kanan |

Timer hanya berjalan selama widget terpasang di bar. Catatan gelas disimpan di memori sesi shell: restart shell mengulang hitungan hari ini, dan counter reset otomatis saat berganti hari.

### Pengaturan

| Setting | Default | Nilai yang diterima | Contoh perintah |
| --- | --- | --- | --- |
| `intervalMinutes` | `60` | 1–480 | `omarchy bar set daniarsyah.water intervalMinutes 45` |
| `dailyGoal` | `8` | 1–20 | `omarchy bar set daniarsyah.water dailyGoal 6` |
| `language` | `system` | `system` / `id` / `en` | `omarchy bar set daniarsyah.water language id` |
| `sound` | `true` | `true` / `false` | `omarchy bar set daniarsyah.water sound false` |

Catatan:

- `intervalMinutes` berlaku penuh pada siklus berikutnya (saat minum berikutnya dicatat atau shell direstart); hitung mundur yang sedang berjalan tidak diubah di tengah.
- `language: system` mengikuti bahasa yang dipilih di Setup > Region > Language; `id`/`en` mengunci widget ini ke satu bahasa, termasuk suaranya.
- Pergantian setting umumnya langsung berlaku. Bila tampilan tidak berubah, restart shell dengan `omarchy-restart-shell`.

### Notifikasi suara

Urutan mesin suara yang dicoba widget: `omarchy-voice say` (model suara Omarchy, bila sudah disetup) → `espeak-ng -v <lang>` → `espeak -v <lang>` → `edge-tts` via `uvx` (`id-ID-GadisNeural` untuk `id`, `en-US-AriaNeural` untuk `en`, `ms-MY-YasminNeural` untuk `ms`) yang diputar dengan `pw-play`. Jalur `edge-tts` membutuhkan internet; jalur model Omarchy/ESpeak bekerja offline. Kegagalan suara tidak mengganggu notifikasi visual.

Frasa yang dibunyikan (contoh Bahasa Indonesia / English):

- Jatuh tempo: “Saatnya minum air. Istirahat sebentar, minum segelas air, lalu klik ikon gelas di bar.”
- Sudah minum: “Minum tercatat. Pengingat berikutnya dalam 60 menit.”
- Target tercapai: “Target air tercapai. Target minum untuk hari ini sudah tercapai. Hebat.”

## Cara hapus (Uninstall)

1. Lepas widget dari bar — hapus entry-nya di `~/.config/omarchy/shell.json` (butuh `jq`):

   ```bash
   jq '.bar.layout |= map_values(map(select(.id != "daniarsyah.water")))' ~/.config/omarchy/shell.json > /tmp/shell.json && mv /tmp/shell.json ~/.config/omarchy/shell.json
   ```

   Cara manual: edit file yang sama dan hapus objek `{"id": "daniarsyah.water", ...}` dari section layout mana pun. Langkah ini sekaligus menghapus semua setting widget.

2. Hapus plugin:

   ```bash
   omarchy plugin remove daniarsyah.water --yes
   ```

   Tanpa `--yes`, perintah meminta konfirmasi interaktif. Karena folder hasil clone memiliki `.git`, `plugin remove` menghapusnya permanen; folder tanpa `.git` dipindahkan ke backup `.bak` oleh perintah yang sama. Alternatif manual: `rm -rf ~/.config/omarchy/plugins/daniarsyah.water`.

3. Restart shell dan verifikasi bersih:

   ```bash
   omarchy-restart-shell
   ls ~/.config/omarchy/plugins/daniarsyah.water   # harus menjawab: No such file or directory
   ```

## Troubleshooting

- **Widget tidak muncul**: pastikan folder plugin bernama `daniarsyah.water` dan berisi `manifest.json` di root, jalankan `omarchy plugin validate ~/.config/omarchy/plugins/daniarsyah.water`, lalu `omarchy-restart-shell`.
- **Suara tidak bunyi**: cek `omarchy bar get daniarsyah.water sound` harus `true`; jalur `edge-tts` butuh internet — sebagai gantinya setup model suara Omarchy (`omarchy models use best voice`) atau pasang `espeak-ng`.
- **Bahasa tidak berubah**: jalankan `omarchy bar set daniarsyah.water language id`, lalu restart shell bila label bar belum berubah.
- **Hitung mundur terasa mundur dari awal**: restart shell mengulang hitung mundur dari `intervalMinutes` penuh; klik kanan widget untuk mencatat minum dan memulai siklus baru.

## Lisensi

MIT — lihat [LICENSE](LICENSE).
