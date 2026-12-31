# M8.5 — Superviseur borné et récupération sûre

## Besoin

La factory reprend déjà après une CI sans verdict (6) ou un échec d'hôte (5).
Un superviseur indépendant des LLM doit relancer ces sorties sans intervention,
sans contourner les limites de sessions ni réattribuer une exécution ambiguë.

## Acceptation

- S1 : `factory-supervisor.sh run [--max N] [--jobs N]` relance seulement 5/6,
  avec un budget de relances et délai configurables. Les codes 0, 2, 3 et 4
  terminent le superviseur ; pas de contournement du budget ou d'une porte métier.
- S2 : le plafond --max est commun aux invocations supervisées, décompté à partir
  du journal extérieur ; les budgets persistants existants restent obligatoires.
  Toute anomalie du journal ou sortie inconnue interdit une nouvelle invocation.
- S3 : un lock de superviseur empêche une autre factory, une commande retry ou
  un autre superviseur de travailler durant le délai de reprise. Exception
  explicite pour le coordinateur lancé par ce superviseur.
- S4 : STOP interdit les nouvelles invocations. Une sortie par signal/exception
  non classée conserve le lock ; ni la disparition d'un PID ni un timeout ne
  prouvent la disparition de ses descendants.
- S5 : une batch complète contenant uniquement des états reserved/canceled,
  sans lock du coordinateur ni du superviseur, est récupérable et archivée.
  Une batch launching/running/finished ou incomplète reste bloquée : un résultat
  peut avoir été produit ou comptabilisé de manière ambiguë.
- S6 : un journal des invocations et un status en lecture seule exposent les
  raisons et locks. Aucun kill de process, suppression forcée de lock, accès à
  un fournisseur ou nouveau contrôle dépendant d'un LLM par le superviseur.

- S7 : une intention de session est enregistrée avant chaque dispatch et
  effacée uniquement après journalisation. Une intention restante bloque
  toute reprise et retry ; en parallèle le lot reste également bloqué.

Les délais et limites du superviseur sont par invocation ; les plafonds totaux
de la factory restent persistants. Un service manager peut relancer un nouveau
cycle si la politique d'exploitation le prévoit. La récupération post-SIGKILL
avec workers ou budget ambigu exige une preuve extérieure d'arrêt et d'audit :
ce jalon ne prétend pas résoudre ce cas automatiquement.
