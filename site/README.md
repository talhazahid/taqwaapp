# TaqwaPath website

This folder is published to GitHub Pages by `.github/workflows/pages.yml`.
The folder itself becomes the site root, so:

- Home: <https://talhazahid.github.io/taqwaapp/>
- Privacy policy: <https://talhazahid.github.io/taqwaapp/privacy.html>
- 404: <https://talhazahid.github.io/taqwaapp/404.html>
- Social preview: <https://talhazahid.github.io/taqwaapp/assets/og-image.png>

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
