# Absensi Napocut (face recognition + lokasi)

Frontend satu halaman (`index.html`) + Supabase (RPC). Taruh di Vercel seperti WMS/Kasirku.

## Pasang
1. Buat project Supabase baru (terpisah dari WMS), buka SQL Editor, jalankan seluruh `supabase.sql`.
2. Isi `config.js` dengan Project URL dan anon key.
3. Deploy folder ini ke Vercel (static). Wajib HTTPS agar kamera dan GPS bisa dipakai.
4. Buka situs > tab Admin. Password awal `ganti-password-ini`, aplikasi memaksa menggantinya.
5. Admin > Lokasi & Aturan: buka dari HP di titik absen, tekan "Pakai lokasi saya sekarang", atur radius, simpan.
6. Admin > Karyawan: tekan "Daftarkan wajah" untuk tiap orang (5 sampel). Cek ulang no. rekening dan gaji harian data awal.
7. Karyawan absen di tab Absen: pilih Masuk/Pulang/Masuk Lembur/Pulang Lembur, kedipkan mata satu kali.

## Aturan (sesuai slip)
- Jam standar 09:00-17:00, dibayar 7 jam/hari. Gaji per jam = gaji harian / 7.
- Telat tidak memotong jam. Pulang lebih awal dibayar sesuai jam hadir. Tanpa tap Pulang dihitung penuh.
- Lembur: Masuk Lembur sebelum 09:00 = 1 jam. Sore/malam dari 17:00 (atau Masuk Lembur sesi malam) sampai Pulang Lembur, dibulatkan ke jam terdekat.
- Lupa absen / izin / salah tap: Admin > Absensi > "+ Absen manual" (hadir penuh atau tap tertentu), atau hapus tap yang salah.
- Periode slip default Selasa-Senin; bisa diubah di tab Penggajian. Unduh Excel mengikuti format slip.

## Keamanan
- Semua tabel RLS terkunci; akses hanya lewat RPC. Lokasi, kecocokan wajah, dan urutan absen diperiksa di server.
- Liveness hanya kedip mata di browser. Tidak kebal terhadap foto/video berkualitas tinggi atau GPS palsu. Untuk risiko tinggi, tambahkan pengawasan manual.
- Data wajah (vektor 128 angka, bukan foto) adalah data biometrik. Beri tahu karyawan dan batasi akses admin.
