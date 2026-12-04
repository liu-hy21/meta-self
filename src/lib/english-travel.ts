import englishTravel from "../../ios/MetaSelfCore/Sources/MetaSelfCore/Resources/EnglishTravel.json";

export type TravelPhrase = { en: string; zh: string; role?: "me" | "staff" };

export type TravelTopic = { id: string; title: string; phrases: TravelPhrase[] };

export type TravelScene = {
  id: string;
  index: string;
  title: string;
  subtitle: string;
  place: string;
  topics: TravelTopic[];
};

export const travelScenes = englishTravel as TravelScene[];
