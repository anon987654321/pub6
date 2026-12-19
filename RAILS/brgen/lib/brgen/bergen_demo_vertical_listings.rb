# frozen_string_literal: true

module Brgen
  # Marketplace listings for the Bergen demo: the five originals plus seven
  # more, each with the copy a real seller writes, the condition a buyer asks
  # about first, and a leaf category the listing actually belongs in.
  #
  # BergenDemoData re-exports them as LISTINGS.
  module BergenDemoVerticalListings
    LISTINGS = [
      {
        user: "anders_fisketorget", title: "Brukt sykkel — Bergen sentrum", price_cents: 3_500_00,
        category: "vehicles-bikes", condition: "good", image: "bergen-bike-sale",
        description: "Trekking sykkel i str. 56, kjøpt ny i 2019 og brukt daglig til og fra Nordnes. " \
                     "Ny kjede og nye bremseklosser i høst; dekkene bør byttes før vinteren. " \
                     "Lås og pakkbærer følger med. Hentes i sentrum, jeg kan vise den på kveldstid."
      },
      {
        user: "marte_kode24", title: "MacBook Air M1, pent brukt", price_cents: 6_500_00,
        category: "electronics-computers", condition: "very_good", image: "bergen-macbook",
        description: "8 GB RAM og 256 GB disk, brukt til skriving og kode i to år. " \
                     "Batteriet holder en hel arbeidsdag med nettleser og editor. " \
                     "Lader og eske følger med. En liten ripe i lokket, ellers pen."
      },
      {
        user: "tor_fana", title: "IKEA sofa, hentes Fana", price_cents: 2_000_00,
        category: "furniture-sofas", condition: "good", image: "bergen-sofa",
        description: "Treseters sofa, kjøpt i 2021 og stått i stue uten kjæledyr. " \
                     "Trekket er vasket to ganger og har en falmet flekk på det ene armlenet. " \
                     "Må hentes, vi bor i første etasje med kort vei til bil."
      },
      {
        user: "hanne_sandviken", title: "Barnevogn, god stand", price_cents: 1_800_00,
        category: "furniture-storage", condition: "good", image: "bergen-stroller",
        description: "Bagvogn med liggedel og regntrekk, brukt til ett barn. " \
                     "Hjulene er fine, bremsen tar godt. Trekket er vasket, og det er en liten flekk " \
                     "på kalesjen som ikke gikk bort. Hentes i Sandviken."
      },
      {
        user: "per_laksevag", title: "Telemarkski + støvler", price_cents: 2_400_00,
        category: "vehicles-parts", condition: "satisfactory", image: "bergen-skis",
        description: "Telemarkski 170 cm med bindinger, og støvler i str. 42. " \
                     "Brukt tre sesonger, sålene er slitt og skiene bør vokses. " \
                     "Fungerer fint til nybegynner som vil prøve før de kjøper nytt."
      },
      {
        user: "eirik_askoy", title: "Kaffekvern, Wilfa Uniform", price_cents: 1_200_00,
        category: "electronics-audio", condition: "new_without_tags", image: "bergen-coffee-grinder",
        description: "Kjøpt i november, brukt under ti ganger. Jeg byttet til en kvern jeg fikk i gave, " \
                     "så denne blir stående. Eske og kvittering følger med. " \
                     "Kverner jevnt nok for filter og presskanne, ikke for espresso."
      },
      {
        user: "tiril_mohlenpris", title: "Spisebord i eik, 120x80", price_cents: 1_500_00,
        category: "furniture-tables", condition: "good", image: "bergen-oak-table",
        description: "Massivt eikebord fra 2018, oljet to ganger i året. " \
                     "Det er merker etter hverdagsbruk, ingen dype riper. " \
                     "Beina kan skrus av, så det går i en vanlig bil."
      },
      {
        user: "vetle_fyllingsdalen", title: "Vinterjakke, str. L", price_cents: 700_00,
        category: "clothing-outerwear", condition: "very_good", image: "bergen-winter-jacket",
        description: "Vindtett jakke med hette, brukt to vintre på sykkel. " \
                     "Glidelåsen er ny, og det er ingen rifter. " \
                     "Passer best til noen rundt 185 cm. Hentes i Fyllingsdalen."
      },
      {
        user: "nora_nordnes", title: "Skrivebord, justerbart", price_cents: 1_900_00,
        category: "furniture-tables", condition: "good", image: "bergen-standing-desk",
        description: "Høydejusterbart skrivebord, 140x70, kjøpt i 2022. " \
                     "Motoren går fint og husker to høyder. Det er en liten skramme på plata " \
                     "etter en flytting. Hentes, det veier en del."
      },
      {
        user: "amina_sentrum", title: "Høyttalere, par, små", price_cents: 900_00,
        category: "electronics-audio", condition: "good", image: "bergen-speakers",
        description: "Aktive høyttalere til skrivebordet, med kabel og volumhjul på forsiden. " \
                     "Brukes med lydkort eller telefon via minijack. " \
                     "Litt sus i det ene elementet på lavt volum, hørbart bare om kvelden."
      },
      {
        user: "jonas_7fjell", title: "Sykkelreparasjon: hjul og gir", price_cents: 0,
        category: "services-repair", condition: nil, image: "bergen-bike-repair",
        description: "Jeg retter hjul og justerer gir i egen kjeller, mest fordi jeg liker det. " \
                     "Tar imot tre sykler i måneden, du betaler for deler. " \
                     "Send melding med hva som er galt og et bilde, så sier jeg om jeg kan hjelpe."
      },
      {
        user: "silje_korall", title: "Ullgenser, håndstrikket", price_cents: 1_100_00,
        category: "clothing-shirts", condition: "new_without_tags", image: "bergen-wool-sweater",
        description: "Strikket i garn fra en lokal butikk, str. M og litt romslig. " \
                     "Aldri brukt, jeg strikket to like og beholder den andre. " \
                     "Håndvask kaldt, tørk flatt."
      },
    ].freeze
  end
end
