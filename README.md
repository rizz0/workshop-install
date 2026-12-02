# Workshop installer

Installs the Workshop on your Mac. The Workshop itself is in a private repo: the installer asks
you to sign in to GitHub and gets it from there.

## Install it

This takes about 10 minutes, once. You need:

- a Mac
- a GitHub account that can see the Workshop (ask Bas)
- a Claude account (ask Bas if you don't have one)

1. **Open Terminal.** Press Command and Space, type `Terminal`, press Return.
2. **Start the installer.** Copy this line, paste it into Terminal, and press Return:

   ```
   curl -fsSL https://raw.githubusercontent.com/rizz0/workshop-install/main/install.sh | sh
   ```

3. **Sign in to GitHub.** Terminal shows a short code. Press Return: GitHub opens in your
   browser. Type the code there and click Authorize.
4. **Wait until Terminal says Done.** The Workshop opens in your browser. You can close Terminal
   now; you won't need it again.

Want to see what it does first? Read [install.sh](install.sh).

---

This repo is a copy, updated automatically: changes made here are overwritten.
