# frozen_string_literal: true

module Brgen
  # Long-form Bergen demo posts: guides, first-person reports and threads that
  # read like a city forum rather than a placeholder feed. BergenDemoData
  # re-exports them as EDITORIAL_POSTS.
  #
  # A comment row is either a string or a hash with :body and :reply_to, where
  # :reply_to is the index of an earlier comment in the same list. The seeder
  # resolves it to parent_id, so a post can carry a conversation instead of a
  # flat wall of replies.
  module BergenDemoEditorialPosts
    EDITORIAL_POSTS = [
      {
        user: "nora_nordnes", community: "bergen", hours_ago: 6, votes: 42,
        title: "Flyttet hit i august: sju ting jeg skulle ønske noen hadde sagt",
        content: "Et halvt år inn og jeg begynner å få oversikt. Her er det jeg brukte lengst tid på å skjønne. Regnet er ikke problemet — det er at det kommer sidelengs, så paraply hjelper bare mot hodet. Skotøy med såle som tåler våt asfalt slår alt annet. Buss og Bybane går dit de går, ikke dit du skal, så bo nær en linje du faktisk bruker. Bydelene har hver sin rytme: Nordnes er stille om kvelden, sentrum er det ikke. Handle mat på lørdag formiddag, ikke søndag ettermiddag. Si ja til den første fjellturen noen foreslår, for det er der vennene dine blir laget. Og sist: kjøp en ordentlig jakke før du kjøper møbler. Møblene kan vente, det kan ikke været.",
        image: "bergen-nordnes-morning",
        comments: [
          "Jakka før møblene er den mest bergenske setningen jeg har lest i år.",
          { body: "Helt enig. Jeg bodde tre måneder på en madrass og hadde en Bergans-jakke. Prioriteringene var riktige.", reply_to: 0 },
          "Bybanen tipset er undervurdert. Jeg flyttet fra Danmarksplass til Nesttun og sparer 25 minutter hver vei.",
          "Legg til: meld deg på en tur med DNT med en gang. Billigere enn å finne folk på bar.", 
        ]
      },
      {
        user: "kari_bybanen", community: "bergen", hours_ago: 9, votes: 31,
        title: "Et år med Bybanen: det jeg vet nå som jeg ikke visste da",
        image: "bergen-bybanen-morning",
        content: "Jeg pendler Byparken–Nesttun hver dag og har gjort det i ett år. Tre ting jeg skulle visst. For det første: gå på bakerste vogn hvis du skal av på Nesttun, det er der trappen treffer fortauet. For det andre: appen er mer presis enn skiltet på holdeplassen, men begge lyver når det er fotballkamp. For det tredje: det er alltid ett minutt å spare på å gå til neste holdeplass i stedet for å vente, hvis du er i rute. Billetten kontrolleres ofte i rushtiden, og det er dyrt å bli tatt. Sist: sett deg på venstre side mot sentrum, utsikten over byen er verdt det alene.",
        comments: [
          "Venstre side-tipset reddet morgenene mine.",
          "Jeg lærte det med bakerste vogn på den harde måten, med barnevogn.",
          { body: "Barnevogn er egen kamp. Bruk midten av vogna, der er det plass.", reply_to: 1 },
          "Enig i at appen er best, men slå på varsel for linje 1 og 2, ellers glemmer du å sjekke.",
        ]
      },
      {
        user: "tiril_mohlenpris", community: "mat", hours_ago: 12, votes: 27,
        title: "Fem hverdagsmiddager til under 150 kroner for to",
        image: "bergen-kitchen-weeknight",
        content: "Ingen av disse krever mer enn 25 minutter, og alle bruker råvarer du får tak i i en vanlig butikk. Mandag: linsesuppe med gulrot, løk og et dryss spisskummen, server med brød. Tirsdag: stekt ris med egg, frosne erter og rester av hva du har. Onsdag: pasta med tomatsaus laget på en boks hermetiske tomater og en halv løk, koke lenge nok til at det blir søtt. Torsdag: fiskekaker i brød med råkost og sitron. Fredag: omelett med potet og purre, pluss en skive ost på toppen. Hemmeligheten er ikke oppskriftene, det er at du kjøper inn én gang for hele uka og kutter grønnsakene på søndag.",
        comments: [
          "Linsesuppa har blitt fast mandag her i huset.",
          "Hvor kjøper du fiskekaker? De billige er ofte mest mel.",
          { body: "Jeg kjøper de på fiskedisken og fryser ned i porsjoner. Dyrere per kilo, men metter mer.", reply_to: 1 },
          "Søndagskutting er hele trikset. 40 minutter, så er uka halvferdig.",
        ]
      },
      {
        user: "sondre_ulriken", community: "kultur", hours_ago: 15, votes: 24,
        title: "Ulriken før jobb: rute, tid og hva du bør ha i sekken",
        image: "bergen-ulriken-trail",
        content: "Jeg har gått opp fra Montana klokka 06:15 tre ganger i uka siden i høst. Det tar 45 minutter opp i rolig tempo, og du er på toppen før skyene legger seg på fjellet. Ta med ett par liter vann, en tynn vindjakke og en lue — det blåser alltid de siste hundre meterne. Skal du ned igjen før jobb, ta banen, den sparer knærne dine og koster mindre enn du tror. Unngå å gå ned samme vei hvis det er vått, steinene på Montana-siden blir glatte. Beste tips: legg skift i bilen eller på jobb, ikke i sekken. Du kommer ned svett, og det er helt greit.",
        comments: [
          "Banen ned er det beste tipset i hele tråden.",
          "Hvor lang tid bruker du ned?",
          { body: "Omtrent 35 minutter på banen, inkludert kø hvis du treffer turistene.", reply_to: 1 },
          "Vindjakke, lue og hansker — selv i mai. Lærte det i fjor.",
        ]
      },
      {
        user: "amina_sentrum", community: "musikk", hours_ago: 20, votes: 19,
        title: "Hvor spiller de små bandene nå?",
        content: "Jeg har prøvd å finne ut hvor de faktisk spiller, de som ikke er store nok for de store scenene. Det jeg har funnet: det skjer mest på torsdager, det annonseres sent, og det koster nesten ingenting. Følg med på oppslagstavla på kafeen ved siden av øvingslokalene, og spør folk i bandet etter neste konsert — de vet alltid om noe som ikke står noe sted. Ta med kontanter til døra. Og går du alene, gå tidlig, for de første to låtene er alltid de beste og lokalet er fullt etter tjue minutter.",
        comments: [
          "Torsdag er den nye fredagen, bekreftet.",
          "Kontanter til døra er så sant. Vipps funker ikke når nettet er dårlig i kjelleren.",
          { body: "Og si hei til bandet etterpå. Det er sånn du blir invitert neste gang.", reply_to: 1 },
        ]
      },
      {
        user: "vetle_fyllingsdalen", community: "bergen", hours_ago: 26, votes: 22,
        title: "Sykkel til jobb hele året — hva som faktisk fungerer",
        image: "bergen-bike-commute",
        content: "Etter fire vintre på sykkel: skjermer er viktigere enn dempere. Våte bein er grunnen til at folk slutter, ikke kulde. Dekk med mønster og litt lavere trykk gir bedre grep enn piggdekk i byen, men i januar bytter jeg likevel. Lys foran og bak, alltid, også i dagslys — du vil bli sett i regnet. Klær i lag, og skift liggende på jobb, ikke i sekken. Vask kjeden oftere enn du tror, saltsørpa spiser den. Og det viktigste: planlegg ruta etter hvor det er lov å sykle, ikke etter korteste vei. Den korteste veien er alltid en tunnel du ikke har lyst til å ta.",
        comments: [
          "Skjermer over dempere — skriver under på den.",
          "Hva gjør du med hendene? Mine blir iskalde uansett hansker.",
          { body: "Skjermer foran på styret og gode votter, ikke hansker. Det er forskjellen.", reply_to: 1 },
          "Tunneltipset burde stått på plakater. Jeg brukte en måned på å finne ut det.",
        ]
      },
      {
        user: "marte_kode24", community: "norge", hours_ago: 30, votes: 17,
        title: "Tre ting som gjorde hjemmekontoret i Bergen levelig",
        content: "Etter to år hjemme har jeg landet på tre ting som faktisk betyr noe. Ett: et rom eller et hjørne som bare er jobb, med dør eller skjerm mellom. To: en fast tur klokka elleve, uansett vær, fordi dagslys i november er en knapp ressurs. Tre: si nei til møter som kunne vært en melding, og ja til de få som krever en tavle. Resten — stol, skjerm, tastatur — er detaljer du kan fikse senere. Det er grensen mellom jobb og hjem som avgjør om du holder i to år, ikke utstyret.",
        comments: [
          "Dagslys i november er ikke en knapp ressurs, det er en valuta.",
          "Turen klokka elleve er den eneste grunnen til at jeg fortsatt ser folk.",
          { body: "Og legg turen før lunsj, ikke etter. Etter lunsj blir den aldri av.", reply_to: 1 },
        ]
      },
      {
        user: "ingrid_ulriken", community: "mat", hours_ago: 36, votes: 21,
        title: "Søndagsbrød: oppskriften jeg har justert i ti år",
        image: "bergen-sunday-bread",
        content: "Fire ingredienser og tid, det er hele hemmeligheten. 500 gram mel, 350 gram vann, 10 gram salt, og en halv teskje tørrgjær. Bland, dekk til, la stå på benken over natta. Neste morgen: brett deigen sammen tre ganger med tjue minutters mellomrom, form til et brød, og stek på 250 grader med en skål vann i bunnen de første ti minuttene. Senk til 220 og stek i tretti minutter til. Det jeg har endret opp gjennom årene er ikke mengdene, men tålmodigheten: deigen skal ha tid, og ovnen skal være ordentlig varm. Brødet blir bedre av at du gjør mindre.",
        comments: [
          "Halv teskje gjær og over natta — det er den eneste metoden som har fungert her.",
          "Steker du i gryte eller på plate?",
          { body: "Gryte med lokk de første ti, så uten lokk. Skorpa blir helt annerledes.", reply_to: 1 },
          "Takk for at du skrev gram og ikke kopper.",
        ]
      },
      {
        user: "henrik_vestland", community: "norge", hours_ago: 44, votes: 15,
        title: "Turen som ble kortere enn planlagt (og hvorfor det var greit)",
        content: "Vi skulle gå hele runden, men værmeldingen snudde i løpet av den første timen. Vi tok beslutningen ved neste skilt: ned igjen, heller enn å fortsette og håpe. Det er den beste beslutningen jeg har tatt på fjellet i år. Ingenting dramatisk skjedde — vi ble våte, vi ble kalde, og vi var hjemme før det ble mørkt. Poenget er at turen ikke ble dårligere av å være kortere. Den ble bare en annen tur. Neste gang tar vi den lange runden, med bedre margin og en ekstra jakke i sekken.",
        comments: [
          "Å snu i tide er en ferdighet, ikke et nederlag.",
          "Værmeldingen her er et forslag, ikke en kontrakt.",
          { body: "Nettopp. Og skiltet du snur ved er alltid der når du trenger det.", reply_to: 0 },
        ]
      },
      {
        user: "eirik_askoy", community: "bergen", hours_ago: 52, votes: 13,
        title: "Askøy–sentrum hver dag: hva pendlingen koster i tid og kroner",
        content: "Jeg har regnet på det, fordi alle spør og ingen vet. Ti turer i uka, fem hver vei. Bussen tar 25 til 40 minutter avhengig av broen, og broen bestemmer alt. I kroner er månedskortet det billigste alternativet hvis du reiser mer enn tolv ganger i uka, og det gjør de fleste. I tid er det verre: regn 20 prosent påslag på alt, fordi det alltid er noe. Det som hjalp meg var å slutte å regne på spart tid og begynne å regne på brukt tid: jeg leser på bussen, og da er pendlingen ikke tapt, bare flyttet.",
        comments: [
          "Broen bestemmer alt — det er hele sannheten om Askøy.",
          "20 prosent påslag er optimistisk i rushtiden.",
          { body: "Enig. Men 20 prosent er nok til å planlegge med.", reply_to: 1 },
          "Bussen som pendlekontor er undervurdert. Jeg har lest mer på bussen enn hjemme.",
        ]
      },
    ].freeze
  end
end
