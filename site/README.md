# TaqwaPath website

This folder is published to GitHub Pages by `.github/workflows/pages.yml`.
The folder itself becomes the site root, so:

- Home: <https://talhazahid.github.io/taqwaapp/>
- Privacy policy: <https://talhazahid.github.io/taqwaapp/privacy.html>
- AdMob sellers file: <https://talhazahid.github.io/taqwaapp/app-ads.txt>
- 404: <https://talhazahid.github.io/taqwaapp/404.html>

## app-ads.txt

`app-ads.txt` contains the authorised seller line used for Google AdMob
verification. Keep it at the site root — do not rename or move it.

```
google.com, pub-1039785764922996, DIRECT, f08c47fec0942fa0
```

In the Play Store listing, set the developer website to the Pages URL above
(the bare domain/path is enough). AdMob reads `app-ads.txt` from that site root.

## Local preview

Open `site/index.html` directly in a browser, or run a tiny server from the
repository root:

```powershell
python -m http.server 8080 --directory site
```

Then visit <http://localhost:8080>.

## Publishing

Push changes to `master`. The workflow uploads this folder and deploys it to
GitHub Pages. In the repository settings, Pages must use **GitHub Actions** as
its source (set once by the repository owner).
