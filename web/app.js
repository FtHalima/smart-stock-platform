const $ = (id) => document.getElementById(id);
const out = $("content"),
  message = $("message");
let token = sessionStorage.getItem("stock-token") || "",
  me = null,
  generation = 0;
const esc = (x) =>
  String(x ?? "—").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ],
  );
const title = (t) => "<h1>" + esc(t) + "</h1>";
const field = (name, label, type = "text", value = "") =>
  "<label>" +
  esc(label) +
  '<input name="' +
  name +
  '" type="' +
  type +
  '" value="' +
  esc(value) +
  '" required></label>';
const format = (n) =>
  Number(n).toLocaleString("fr-FR", { maximumFractionDigits: 2 });
const metric = (n, t) =>
  '<div class="stat"><strong>' + esc(n) + "</strong>" + esc(t) + "</div>";
function tell(text, error = false) {
  message.hidden = !text;
  message.className = error ? "err" : "";
  message.textContent = text;
}
function table(cols, rows) {
  return (
    '<div class="scroller"><table><thead><tr>' +
    cols.map((x) => "<th>" + esc(x) + "</th>").join("") +
    "</tr></thead><tbody>" +
    rows
      .map(
        (r) =>
          "<tr>" + r.map((v) => "<td>" + esc(v) + "</td>").join("") + "</tr>",
      )
      .join("") +
    "</tbody></table></div>"
  );
}
async function api(url, method = "GET", body, key) {
  const headers = {};
  if (token) headers.Authorization = "Bearer " + token;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  if (key) headers["Idempotency-Key"] = key;
  const response = await fetch(url, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await response.json();
  if (!response.ok) {
    if (response.status === 401 && me) {
      sessionStorage.removeItem("stock-token");
      token = "";
      me = null;
      location.hash = "connexion";
    }
    throw Error(data.erreur || "Requête refusée.");
  }
  return data;
}
function handle(button, fn) {
  return async (e) => {
    e?.preventDefault();
    if (button.disabled) return;
    button.disabled = true;
    tell("");
    try {
      await fn();
    } catch (err) {
      tell(err.message, true);
    } finally {
      button.disabled = false;
    }
  };
}
function form(id, fn) {
  const el = $(id);
  el.onsubmit = handle(el.querySelector("button"), () =>
    fn(Object.fromEntries(new FormData(el)), el),
  );
}
function tap(id, fn) {
  $(id).onclick = handle($(id), fn);
}
function links() {
  let l = { catalogue: "Catalogue" };
  if (!me) l.connexion = "Connexion";
  else {
    if (me.role === "client") l.commandes = "Mes commandes";
    if (["admin", "responsable"].includes(me.role)) l.operations = "Dépôt";
    if (["admin", "analyste"].includes(me.role)) l.donnees = "Données";
    if (me.role !== "client") l.previsions = "Prévisions";
    if (me.role === "admin") l.equipe = "Utilisateurs";
    l.profil = "Profil";
  }
  return l;
}
function session(data) {
  token = data.token;
  sessionStorage.setItem("stock-token", token);
  me = data;
}
$("logout").onclick = handle($("logout"), async () => {
  await api("/deconnexion", "POST", {});
  sessionStorage.removeItem("stock-token");
  token = "";
  me = null;
  location.hash = "catalogue";
  await render();
});
async function render() {
  const version = ++generation;
  const current = () => version === generation;
  const l = links();
  let route = location.hash.slice(1).split("?")[0] || "catalogue";
  if (!Object.hasOwn(l, route)) route = me ? "catalogue" : "connexion";
  $("nav").innerHTML = Object.entries(l)
    .map(
      ([id, label]) =>
        '<a href="#' +
        id +
        '" ' +
        (route === id ? 'aria-current="page"' : "") +
        ">" +
        label +
        "</a>",
    )
    .join("");
  $("logout").hidden = !me;
  tell("");
  out.textContent = "Chargement…";
  try {
    await screens[route](current);
  } catch (err) {
    if (current()) {
      out.textContent = "";
      tell(err.message, true);
    }
  }
}
const screens = {};
screens.connexion = async () => {
  function show(newAccount) {
    out.innerHTML =

            `<section class="auth-bandeau" aria-label="StockCosmétiques">
         <div>
           <p class="auth-marque"><strong>Stock</strong>Cosmétiques</p>
           <p class="auth-accroche"><strong>Ta beauté,</strong><br>toujours en stock.</p>
         </div>
         <img class="auth-photo" src="/web/images/produits/serum-vitamine-c.jpg"
              alt="Flacon de sérum vitamine C">
       </section>` +
      '<div class="panel auth-carte">' +
      title(newAccount ? "Créer un compte client" : "Connexion") +
      '<form class="stack" id="account">' +

      (newAccount ? field("nom", "Nom affiché") : "") +
      field("identifiant", "Identifiant") +
      field("mot_de_passe", "Mot de passe (8 caractères minimum)", "password") +
      "<button>" +
      (newAccount ? "Créer mon compte" : "Se connecter") +
      '</button></form><button class="alt" id="swap">' +
      (newAccount ? "Déjà inscrit ?" : "Créer un compte client") +
      "</button></div>";
    $("swap").onclick = () => show(!newAccount);
    form("account", async (d) => {
      if (newAccount) await api("/inscription", "POST", d);
      session(await api("/connexion", "POST", d));
      location.hash = "catalogue";
    });
  }
  show(false);
};
screens.profil = async () => {
  out.innerHTML =
    title("Mon profil") +
    '<div class="panel"><p>' +
    esc(me.identifiant) +
    " · " +
    esc(me.role) +
    '</p><form id="profile">' +
    field("nom", "Nom affiché", "text", me.nom) +
    "<button>Enregistrer</button></form></div>";
  form("profile", async (d) => {
    Object.assign(me, await api("/profil", "PATCH", d));
    tell("Profil enregistré.");
  });
};
screens.catalogue = async (current) => {
    const [products, photos] = await Promise.all([
    api("/produits"),
    fetch("/web/images/produits/photos.json")
      .then((response) => response.ok ? response.json() : {})
      .catch(() => ({})),
  ]);
  if (!current()) return;
    const cartes = products.map((p, i) => {
    let action = "";

    if (p.disponibilite === "rupture") {
      const actionRupture = me?.role === "admin"

        ? `<a class="action" href="#operations?sku=${encodeURIComponent(p.sku)}">Réapprovisionner au dépôt</a>`

        : '<button type="button" disabled>Commander</button>';

      action = `
        <p>Rupture de stock</p>
        ${actionRupture}`;

    } else if (p.disponibilite !== "disponible") {
      action = `
        <p>Disponibilité à vérifier</p>
        <button type="button" disabled>Commander</button>`;
    } else if (me?.role === "client") {
      action = `
        <form id="buy${i}">
          <label>Quantité
            <input name="qty" type="number" min="1" step="1" value="1" required>
          </label>
          <button type="submit">Commander</button>
        </form>`;
    } else if (!me) {
      action = `<a href="#connexion">Se connecter pour commander</a>`;
    }

    return `
     <article class="panel" data-categorie="${esc(p.categorie || "")}">
        <h2>${esc(p.nom)}</h2>

        <img
          class="photo-produit"
          src="${photos[p.sku]
            ? `/web/images/produits/${encodeURIComponent(photos[p.sku])}`
            : `/produits/${encodeURIComponent(p.sku)}/photo`}"
          alt="${esc(p.nom)}"
          loading="lazy"
        >

        <p class="muted">${[
          p.categorie,
          p.format_ml ? `${p.format_ml} ml` : "",
        ].filter(Boolean).map(esc).join(" · ")}</p>
        ${action}
      </article>`;
  });

    out.innerHTML =
    title(me?.role === "admin" ? "Catalogue des produits" : "Prends soin de ta peau") +


    `<div class="outils-catalogue">
  <div>
    <label for="filtre-categorie">Catégorie des produits</label>
    <div class="select-categorie">
      <select id="filtre-categorie">
        <option value="">Tous les produits</option>
        <option value="Visage">Visage</option>
        <option value="Corps">Corps</option>
      </select>
    </div>
  </div>

  <div>
    <label for="recherche-produit">Rechercher un produit</label>

    <input id="recherche-produit" type="search" placeholder="Ex. : sérum, crème, gel">
  </div>
</div>
<div class="grid" id="grille-produits">${cartes.join("")}</div>`;


  const filtreCategorie = document.getElementById("filtre-categorie");
  const fichesProduits = document.querySelectorAll(
    "#grille-produits [data-categorie]"
  );

  const rechercheProduit = document.getElementById("recherche-produit");
  const messageVide = document.createElement("p");
  messageVide.textContent = "Aucun produit ne correspond à votre recherche.";
  messageVide.setAttribute("role", "status");
  messageVide.hidden = true;
  document.getElementById("grille-produits").after(messageVide);

  function normaliser(texte) {
    return texte.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
  }

  function filtrerProduits() {
    const categorie = filtreCategorie.value;
    const recherche = normaliser(rechercheProduit.value);
    let nombreVisible = 0;

    for (const fiche of fichesProduits) {
      const nom = normaliser(fiche.querySelector("h2").textContent);
      const bonneCategorie = !categorie || fiche.dataset.categorie === categorie;
      fiche.hidden = !(bonneCategorie && nom.includes(recherche));
      if (!fiche.hidden) nombreVisible++;
    }

    messageVide.hidden = nombreVisible > 0;
  }

  filtreCategorie.addEventListener("change", filtrerProduits);
  rechercheProduit.addEventListener("input", filtrerProduits);
  filtrerProduits();
  products.forEach((p, i) => {
    if (!$("buy" + i)) return;
    let key = "",
      last = 0;
    form("buy" + i, async (d) => {
      const qty = Number(d.qty);
      if (qty !== last) {
        key = crypto.randomUUID();
        last = qty;
      }
      const r = await api(
        "/commandes",
        "POST",
        { lignes: [{ sku: p.sku, quantite: qty }] },
        key,
      );
      await render();
      tell("Commande n° " + r.id + " confirmée.");
    });
  });
};
screens.commandes = async (current) => {
  const rows = await api("/commandes/miennes");
  if (!current()) return;
  out.innerHTML = title("Mes commandes") + orderTable(rows);
};
function orderTable(rows) {
  return rows.length
    ? table(
        ["N°", "Client", "Statut", "Articles"],
        rows.map((o) => [
          o.id,
          o.client,
          o.statut,
          o.lignes.map((l) => l.sku + " × " + l.quantite).join(", "),
        ]),
      )
    : "<p>Aucune commande.</p>";
}
screens.operations = async (current) => {

  const [ps, orders, commandesFournisseur] = await Promise.all([
    api("/gestion/produits"),
    api("/commandes"),
    api("/gestion/commandes-fournisseur"),
  ]);

  if (!current()) return;
  out.innerHTML =
        title("Opérations du dépôt") +
    '<section class="panel"><h2>Stock disponible à la vente</h2>' +
    table(
      ["Produit", "Quantité disponible", "Unité"],
      ps.map((p) => [
        p.nom,
        p.stock_disponible ?? "À vérifier",
        p.unite,
      ]),
    ) +
    "</section>" +
    '<section class="panel"><h2>Réception fournisseur</h2><form id="receipt"><label>Produit<select name="sku">' +
    ps
      .map(
        (p) => '<option value="' + esc(p.sku) + '">' + esc(p.nom) + "</option>",
      )
      .join("") +
    '</select></label><label>Quantité reçue<input name="quantite" type="number" min="1" required></label><button>Enregistrer la réception</button></form></section><section class="panel"><h2>Commandes clients</h2>' +
    orderTable(orders) +
    '<form id="close"><label>Commande<select name="id">' +
    orders
      .filter((o) => o.statut === "confirmée")
      .map((o) => "<option>" + o.id + "</option>")
      .join("") +
    '</select></label><label>Décision<select name="statut"><option>expédiée</option><option>annulée</option></select></label><button>Appliquer</button></form></section>';
  let key = "",
    previous = "";

  
  out.insertAdjacentHTML("afterbegin", `

    <section class="panel">
      <h2>Ajouter un produit</h2>
      <form id="ajout-produit" class="stack">
        <label>Référence
          <input name="sku" placeholder="MASQUE_VISAGE" maxlength="50"
                 pattern="[A-Za-z0-9][A-Za-z0-9_\\-]*" required>
        </label>
        <label>Nom du produit
          <input name="nom" placeholder="Masque hydratant visage" maxlength="150" required>
        </label>
        <label>Catégorie
          <select name="categorie">
            <option>Visage</option>
            <option>Corps</option>
          </select>
        </label>
        <label>Format en ml
          <input name="format_ml" type="number" min="1" step="1" placeholder="75" required>
        </label>
        <label>Unité de vente
          <select name="unite">
            <option>pot</option>
            <option>flacon</option>
            <option>tube</option>
          </select>
        </label>
        <label>Photo du produit · JPG, PNG ou WebP · 5 Mo maximum
          <input name="photo" type="file" accept="image/jpeg,image/png,image/webp" required>
        </label>
        <button type="submit">Enregistrer le produit</button>
      </form>
    </section>
  `);

  form("ajout-produit", async (d) => {
    const photo = d.photo;
    if (!(photo instanceof File) || photo.size === 0) {
      throw Error("Choisissez une photo du produit.");
    }
    if (photo.size > 5 * 1024 * 1024) {
      throw Error("La photo dépasse 5 Mo.");
    }

    const imageBase64 = await new Promise((resolve, reject) => {
      const lecteur = new FileReader();
      lecteur.onload = () => resolve(lecteur.result.split(",")[1]);
      lecteur.onerror = () => reject(Error("Impossible de lire la photo."));
      lecteur.readAsDataURL(photo);
    });

    const produit = await api("/gestion/produits", "POST", {
      sku: d.sku.trim().toUpperCase(),
      nom: d.nom.trim(),
      categorie: d.categorie,
      format_ml: Number(d.format_ml),
      unite: d.unite,
      image_base64: imageBase64,
    });

    await render();
    tell(`Produit ${produit.sku} enregistré. Stock initial : 0.`);
  });

  const parametresDepot = new URLSearchParams(location.hash.split("?")[1] || "");
  const skuChoisi = parametresDepot.get("sku");

  const optionsProduits = ps.map((p) =>
    `<option value="${esc(p.sku)}"${p.sku === skuChoisi ? " selected" : ""}>
       ${esc(p.nom)}
     </option>`
  ).join("");

  const tableauFournisseur = commandesFournisseur.length
    ? table(
        ["N°", "Produit", "Fournisseur", "Quantité attendue"],
        commandesFournisseur.map((c) => [
          c.id, c.produit, c.fournisseur, c.quantite,
        ])
      )
    : "<p>Aucune commande fournisseur en attente.</p>";

  out.insertAdjacentHTML("afterbegin", `
    <section class="panel">
      <h2>Commander au fournisseur</h2>
      <form id="commande-fournisseur" class="stack">
        <label>Produit
          <select name="sku" required>${optionsProduits}</select>
        </label>
        <label>Nom du fournisseur
          <input name="fournisseur" maxlength="150" required>
        </label>
        <label>Quantité à commander
          <input name="quantite" type="number" min="1" step="1" required>
        </label>
        <button type="submit">Enregistrer la commande fournisseur</button>
      </form>
    </section>
    <section class="panel">
      <h2>Commandes fournisseur en attente</h2>
      <div id="commandes-en-attente">${tableauFournisseur}</div>
    </section>
  `);
  const tableauAttente = document.querySelector("#commandes-en-attente table");

  if (tableauAttente) {
    const entete = document.createElement("th");
    entete.textContent = "Livraison";
    tableauAttente.tHead.rows[0].append(entete);

    Array.from(tableauAttente.tBodies[0].rows).forEach((ligne, index) => {
      const commande = commandesFournisseur[index];
      const bouton = document.createElement("button");
      bouton.type = "button";
      bouton.textContent = "Réceptionner";
      ligne.insertCell().append(bouton);

      bouton.onclick = handle(bouton, async () => {
        const resultat = await api(
          `/gestion/commandes-fournisseur/${commande.id}/reception`,
          "POST",
          {}
        );

        await render();
        tell(resultat.deja_receptionnee
          ? `La commande n° ${commande.id} avait déjà été réceptionnée.`
          : `Réception enregistrée : ${commande.quantite} unité(s) de ${commande.produit}.`);
      });
    });
  }

  let derniereDemande = "";
  let cleFournisseur = "";

  form("commande-fournisseur", async (d) => {
    const demande = {
      sku: d.sku,
      fournisseur: d.fournisseur.trim(),
      quantite: Number(d.quantite),
    };

    const signature = JSON.stringify(demande);
    if (signature !== derniereDemande) {
      cleFournisseur = crypto.randomUUID();
      derniereDemande = signature;
    }

    const commande = await api(
      "/gestion/commandes-fournisseur", "POST", demande, cleFournisseur
    );

    await render();
    tell(`Commande fournisseur n° ${commande.id} enregistrée, en attente de livraison.`);
  });

form("receipt", async (d) => {
    const sig = JSON.stringify(d);
    if (previous !== sig) {
      key = crypto.randomUUID();
      previous = sig;
    }
    await api(
      "/receptions",
      "POST",
      { sku: d.sku, quantite: Number(d.quantite) },
      key,
    );
    await render();
    tell("Réception enregistrée.");
  });
  const policy = document.createElement("section");
  policy.className = "panel";
  policy.innerHTML =
    '<h2>Paramètres de réapprovisionnement</h2><form id="policy"><label>Produit<select id="policy-sku" name="sku">' +
    ps
      .map(
        (p) => '<option value="' + esc(p.sku) + '">' + esc(p.nom) + "</option>",
      )
      .join("") +
    '</select></label><label>Délai fournisseur (jours)<input id="lead" name="lead" type="number" min="1" max="90" required></label>' +
    '<label>Stock de sécurité<input id="safety" name="safety" type="number" min="0" required></label><button>Enregistrer les paramètres</button></form>';
  out.append(policy);
  function showPolicy() {
    const p = ps.find((product) => product.sku === $("policy-sku").value);
    if (p) {
      $("lead").value = p.delai_jours;
      $("safety").value = p.stock_securite;
    }
  }
  $("policy-sku").onchange = showPolicy;
  showPolicy();
  form("policy", async (d) => {
    await api(
      "/produits/" + encodeURIComponent(d.sku) + "/parametres",
      "PATCH",
      { delai_jours: Number(d.lead), stock_securite: Number(d.safety) },
    );
    await render();
    tell(
      "Paramètres enregistrés. Relancez l’analyse pour mettre à jour les prévisions.",
    );
  });
  form("close", async (d) => {
    if (!d.id) throw Error("Aucune commande en attente.");
    await api("/commandes/" + d.id, "PATCH", { statut: d.statut });
    await render();
    tell("Commande mise à jour.");
  });
};
screens.equipe = async (current) => {
  const users = await api("/utilisateurs");
  if (!current()) return;
  out.innerHTML =
    title("Utilisateurs") +
    table(
      ["Identifiant", "Nom", "Rôle"],
            users.map((u) => [
        u.identifiant,
        u.nom,
        { client: "Client", admin: "Gestionnaire" }[u.role] ?? u.role,
      ]),
    ) +
    '<section class="panel"><form id="roles"><label>Compte<select name="login">' +
    users
      .filter((u) => u.identifiant !== me.identifiant)
      .map((u) => "<option>" + esc(u.identifiant) + "</option>")
      .join("") +
    '</select></label><label>Rôle<select name="role">' +
        '<option value="client">Client</option>' +
    '<option value="admin">Gestionnaire</option>' +
    "</select></label><button>Attribuer le rôle</button></form></section>";
  form("roles", async (d) => {
    if (!d.login) throw Error("Choisir un compte.");
    await api(
      "/utilisateurs/" + encodeURIComponent(d.login) + "/role",
      "PATCH",
      { role: d.role },
    );
    await render();
    tell("Rôle mis à jour.");
  });
};

screens.donnees = async (current) => {
  const sets = await api("/datasets");
  if (!current()) return;
  out.innerHTML =
    title("Analyse des ventes") +
    '<details class="panel"><summary>Importer un fichier CSV</summary><form class="stack" id="upload">' +
    field("titre", "Titre") +
    field("description", "Description") +
    field("categorie", "Catégorie") +
    field("source", "Source") +
    '<label>Fichier CSV<input type="file" name="file" accept=".csv" required></label><small>Colonnes : sku, day, sold, was_available. Dates AAAA-MM-JJ.</small><button>Importer</button></form></details>' +
    (sets.length
      ? '<div class="row"><label>Jeu de données<select id="set">' +
        sets
          .map(
            (s) => '<option value="' + s.id + '">' + esc(s.titre) + "</option>",
          )
          .join("") +
        '</select></label><button id="analyze">Calculer les prévisions</button>' +
        (me.role === "admin"
          ? '<button class="alt" id="delete">Supprimer le dataset</button>'
          : "") +
        '</div><div id="explorer"></div>'
      : "<p>Importez le premier jeu de données.</p>");
  form("upload", async (d) => {
    const file = d.file;
    if (file.size > 2_000_000) throw Error("Le CSV doit faire moins de 2 Mo.");
    delete d.file;
    d.csv = await file.text();
    const result = await api("/datasets", "POST", d);
    await render();
    tell(
      result.lignes_valides +
        " lignes importées. Qualité : " +
        result.qualite +
        " %.",
    );
  });
  if (!sets.length) return;
  async function explore() {
    const id = Number($("set").value);
    const s = sets.find((x) => x.id === id);
    const rows = await api("/datasets/" + id);
    if (!current() || Number($("set").value) !== id) return;
    $("explorer").innerHTML =
      '<section class="panel"><h2>' +
      esc(s.titre) +
      "</h2><p>" +
      esc(s.description) +
      "</p><small>Source : " +
      esc(s.source) +
      " · " +
      esc(s.categorie) +
      " · " +
      esc(s.responsable) +
      " · " +
      esc(s.date.slice(0, 10)) +
      "</small><p>" +
      s.lignes +
      " lignes sources, 4 colonnes. Qualité : " +
      s.qualite +
      " %. Lignes écartées : " +
      s.rejetees +
      ". " +
      esc(
        Object.entries(s.erreurs)
          .map(([k, v]) => k + " : " + v)
          .join(", "),
      ) +
      "</p><small>Référence (texte), jour (date), ventes (entier), disponibilité (booléen).</small></section>" +
      '<div class="row"><label>Référence<input id="q" type="search"></label><label>Du<input type="date" id="start"></label><label>Au<input type="date" id="end"></label><label>Tri<select id="sort"><option value="day">Date</option><option value="sold">Ventes décroissantes</option><option value="sku">Produit</option></select></label></div><div id="stats"></div>';
    let page = 0;
    function draw() {
      const query = $("q").value.toLowerCase(),
        first = $("start").value,
        last = $("end").value;
      const filtered = rows.filter(
        (r) =>
          r.sku.toLowerCase().includes(query) &&
          (!first || r.day >= first) &&
          (!last || r.day <= last),
      );
      const sort = $("sort").value;
      filtered.sort((a, b) =>
        sort === "sold" ? b.sold - a.sold : a[sort].localeCompare(b[sort]),
      );
      const byDay = {},
        bySku = {};
      let sum = 0,
        min = Infinity,
        max = 0,
        available = 0;
      for (const r of filtered) {
        sum += r.sold;
        min = Math.min(min, r.sold);
        max = Math.max(max, r.sold);
        available += Number(r.was_available);
        bySku[r.sku] = (bySku[r.sku] || 0) + r.sold;
        byDay[r.day] = (byDay[r.day] || 0) + r.sold;
      }
      const n = filtered.length;
      const share = n ? (100 * available) / n : 0;
      const ranked = Object.entries(bySku).sort((a, b) => b[1] - a[1]);
      const bins = [
        ["0", 0],
        ["1–2", 0],
        ["3–5", 0],
        ["6+", 0],
      ];
      for (const r of filtered)
        bins[r.sold === 0 ? 0 : r.sold <= 2 ? 1 : r.sold <= 5 ? 2 : 3][1]++;
      function bars(items) {
        const peak = Math.max(1, ...items.map((x) => x[1]));
        return (
          '<div class="bars">' +
          items
            .map(
              ([k, v]) =>
                '<div style="width:' +
                Math.max(12, (100 * v) / peak) +
                '%">' +
                esc(k) +
                " · " +
                v +
                "</div>",
            )
            .join("") +
          "</div>"
        );
      }
      $("stats").innerHTML =
        '<div class="metrics">' +
        metric(sum, "Unités vendues") +
        metric(n ? format(sum / n) : "—", "Moyenne par observation") +
        metric(n ? min + " / " + max : "—", "Minimum / maximum") +
        metric(n, "Observations filtrées") +
        '</div><section class="panel"><h2>Évolution des ventes</h2><canvas id="trend" aria-label="Ventes quotidiennes"></canvas><small id="range"></small></section><div class="grid"><section class="panel"><h2>Classement par produit</h2>' +
        bars(ranked) +
        '</section><section class="panel"><h2>Distribution des ventes</h2>' +
        bars(bins) +
        '</section><section class="panel"><h2>Disponibilité observée</h2><div class="pie" style="background:conic-gradient(#52735a ' +
        share +
        '%,#d9ded5 0)"></div><small>' +
        format(share) +
        " % des observations en stock</small></section></div>" +
        '<section class="panel"><h2>Observations</h2>' +
        table(
          ["Référence", "Date", "Ventes", "Disponible"],
          filtered
            .slice(page * 50, page * 50 + 50)
            .map((r) => [
              r.sku,
              r.day,
              r.sold,
              r.was_available ? "Oui" : "Non",
            ]),
        ) +
        '<div class="row"><button class="alt" id="prev">Précédent</button><span>Page ' +
        (page + 1) +
        " / " +
        Math.max(1, Math.ceil(n / 50)) +
        '</span><button class="alt" id="next">Suivant</button></div></section>';
      $("prev").disabled = page === 0;
      $("next").disabled = (page + 1) * 50 >= n;
      $("prev").onclick = () => {
        page--;
        draw();
      };
      $("next").onclick = () => {
        page++;
        draw();
      };
      const days = Object.entries(byDay).sort();
      const can = $("trend");
      const ctx = can.getContext("2d");
      can.width = Math.max(200, can.clientWidth);
      can.height = 150;
      const peak = Math.max(1, ...days.map((x) => x[1]));
      ctx.strokeStyle = "#496d55";
      ctx.lineWidth = 3;
      ctx.beginPath();
      days.forEach((d, i) => {
        const x = 5 + (i * (can.width - 10)) / Math.max(1, days.length - 1),
          y = 140 - (130 * d[1]) / peak;
        if (i) ctx.lineTo(x, y);
        else ctx.moveTo(x, y);
      });
      ctx.stroke();
      $("range").textContent = days.length
        ? days[0][0] +
          " au " +
          days.at(-1)[0] +
          " · maximum journalier : " +
          peak +
          " unités"
        : "Aucune observation";
    }
    for (const name of ["q", "start", "end", "sort"])
      $(name).oninput = () => {
        page = 0;
        draw();
      };
    draw();
  }
  $("set").onchange = () => explore().catch((e) => tell(e.message, true));
  tap("analyze", async () => {
    await api("/datasets/" + $("set").value + "/analyser", "POST", {});
    location.hash = "previsions";
  });
  if ($("delete"))
    tap("delete", async () => {
      if (confirm("Supprimer ce dataset et ses analyses ?")) {
        await api("/datasets/" + $("set").value, "DELETE");
        await render();
      }
    });
  await explore();
};
screens.previsions = async (current) => {

    const [analysis, commandesEnAttente] = await Promise.all([
    api("/previsions"),
    api("/gestion/commandes-fournisseur"),
  ]);

  const unitesAttendues = new Map();
  for (const commande of commandesEnAttente) {
    const total = unitesAttendues.get(commande.sku) || 0;
    unitesAttendues.set(commande.sku, total + commande.quantite);
  }

  if (!current()) return;
  const ps = analysis.produits;
  out.innerHTML =
    title("Prévisions de rupture") +
    "<p>Analyse n° " +
    analysis.id +
    " du " +
    esc(analysis.date) +
    " · dataset n° " +
    analysis.dataset_id +
    '. Stock au moment du calcul.</p><div class="metrics">' +
    metric(
      ps.filter((x) => x.risque_7_jours).length,
      "Produits à risque sous 7 jours",
    ) +
    metric(
      ps.reduce((s, x) => s + (x.a_commander || 0), 0),
            "Besoin total estimé lors de l’analyse",
    ) +
    '</div><div class="grid">' +
    ps
      .map(
        (p, i) =>
          '<article class="panel"><small>' +
          esc(p.sku) +
          "</small><h2>" +
          esc(p.nom) +
          "</h2>" +
          "<p>En attente de livraison actuellement : <strong>" +
          (unitesAttendues.get(p.sku) || 0) +
          " unité(s)</strong></p>" +
          (p.modele
            ? "<p>Disponible : " +
              esc(p.stock_disponible) +
              " · Sécurité : " +
              p.stock_securite +
              "</p><p>Demande à 7 jours : " +
              p.demande_7_jours +
              "<br>Demande sur le délai de " +
              p.delai_jours +
              " j : " +
              p.demande_delai +
              "</p><strong>" +
              (p.a_commander === null
                ? "Relevé de stock requis"
                 : "Besoin estimé lors de l’analyse : " + p.a_commander + " unité(s)") +
              "</strong><p>MAE : " +
              p.modele.mae +
              " · Référence : " +
              p.modele.mae_reference +
              " unité(s)/jour sur " +
              p.modele.jours_test +
              ' jours.</p><button id="explain' +
              i +
              '">Expliquer la décision</button><p id="answer' +
              i +
              '"></p>'
            : "<p>Historique récent insuffisant pour évaluer la prévision.</p>") +
          "<details><summary>" +
          p.pics.length +
          " pic(s) de ventes</summary>" +
          table(
            ["Date", "Observé", "Seuil"],
            p.pics.map((s) => [s.date, s.ventes, s.seuil]),
          ) +
          "</details></article>",
      )
      .join("") +
    "</div>";
  ps.forEach((p, i) => {
    if ($("explain" + i))
      tap("explain" + i, async () => {
        $("answer" + i).textContent = (
          await api(
            "/previsions/" + encodeURIComponent(p.sku) + "/explication",
            "POST",
            {},
          )
        ).explication;
      });
  });
};
window.addEventListener("hashchange", render);
if (token) {
  try {
    me = await api("/profil");
  } catch {
    token = "";
    sessionStorage.removeItem("stock-token");
  }
}
await render();
