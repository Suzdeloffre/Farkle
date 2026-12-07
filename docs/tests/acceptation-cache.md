# Acceptation : cache et écran de chargement

| Id | Scénario | Vérif. |
|---|---|---|
| A-70 | Plusieurs écrans qui écoutent la même donnée (profil, amis, invitations, parties en cours, salons, historique) partagent un seul abonnement Firestore ; le même objet `Stream` est rendu à chaque appel. | Auto (`test/cache_test.dart`) |
| A-71 | Quand le dernier écran se désabonne, l'abonnement Firestore est fermé ; le suivant le rouvre (l'accueil reste silencieux pendant une partie, cf. A-25). | Auto |
| A-72 | Un écran qui arrive plus tard reçoit tout de suite la dernière valeur sans relecture ; après une erreur, l'abonnement est rouvert au prochain écouteur. | Auto |
| A-73 | Redessiner l'accueil (compte réémis, pseudo modifié) ne recrée aucun flux : 1 profil, 1 amis, 1 invitations, 1 parties en cours. | Auto |
| A-74 | Le chargeur affiche le dé et le message exact « Vous entrez dans une taverne, mais un gros barbu vous empêche d'accéder aux tables de jeu, patientez… ». | Auto (`test/loader_test.dart`) |
| A-75 | Le dé roule (position et face changent). | Auto |
| A-76 | Avec « réduire les animations », le dé reste immobile et aucune animation ne tourne. | Auto |
| A-77 | Le salon (`TableScreen`) affiche le chargeur tant que le salon n'est pas arrivé, puis le remplace. | Auto |
| A-78 | Au démarrage sur le web : dé CSS animé et message sur fond parchemin dès l'ouverture, puis le même écran dans Flutter pendant Firebase/App Check, sans clignotement, puis l'accueil. | Manuel (navigateur) |
| A-79 | Persistance web : après un premier chargement, recharger la page (même hors ligne un instant) affiche amis, parties en cours et historique depuis le cache ; deux onglets ouverts ensemble fonctionnent. Sur mobile, le cache est déjà actif. | Manuel (navigateur, téléphone) |
