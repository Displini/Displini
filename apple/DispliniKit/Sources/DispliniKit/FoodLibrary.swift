import Foundation

/// Common foods that can be found without a connection.
///
/// The numbers per 100 grams come from the USDA National Nutrient Database for Standard Reference, release 28, which
/// is in the public domain. The usual portions are our own round numbers. For drinks, a gram stands for a milliliter.
public enum FoodLibrary {
    public static let foods: [FoodItem] = table.split(separator: "\n").compactMap { FoodItem(row: $0, isDrink: false) }
    public static let drinks: [FoodItem] = drinkTable.split(separator: "\n").compactMap { FoodItem(row: $0, isDrink: true) }
    static let drinkNames = Set(drinks.map { $0.name.lowercased() })

    /// Name, Dutch names, kcal, protein, carbs, fat, grams in a portion and what that portion is called.
    private static let table = """
Apple|appel|52|0.3|13.8|0.2|150|piece
Banana|banaan|89|1.1|22.8|0.3|120|piece
Pear|peer|57|0.4|15.2|0.1|160|piece
Orange|sinaasappel|47|0.9|11.8|0.1|140|piece
Mandarin|mandarijn tangerine|53|0.8|13.3|0.3|75|piece
Strawberries|aardbeien|32|0.7|7.7|0.3|100|bowl
Blueberries|blauwe bessen|57|0.7|14.5|0.3|75|handful
Raspberries|frambozen|52|1.2|11.9|0.7|75|handful
Grapes|druiven|69|0.7|18.1|0.2|100|bunch
Kiwi|kiwi|61|1.1|14.7|0.5|70|piece
Mango|mango|60|0.8|15|0.4|165|bowl
Pineapple|ananas|50|0.5|13.1|0.1|165|bowl
Watermelon|watermeloen|30|0.6|7.5|0.1|200|slice
Peach|perzik|39|0.9|9.5|0.2|130|piece
Avocado|avocado|160|2|8.5|14.7|75|half
Raisins|rozijnen|299|3.1|79.2|0.5|30|handful
Medjool date|dadel|277|1.8|75|0.1|24|piece
Tomato|tomaat|18|0.9|3.9|0.2|80|piece
Cucumber|komkommer|15|0.7|3.6|0.1|50|portion
Carrot, raw|wortel|41|0.9|9.6|0.2|80|piece
Carrots, cooked|wortels|35|0.8|8.2|0.2|150|portion
Broccoli, cooked|broccoli|35|2.4|7.2|0.4|150|portion
Cauliflower, cooked|bloemkool|23|1.8|4.1|0.5|150|portion
Spinach, raw|spinazie|23|2.9|3.6|0.4|30|handful
Spinach, cooked|spinazie|23|3|3.8|0.3|150|portion
Lettuce|sla|13|1.4|2.2|0.2|50|bowl
Red bell pepper|paprika|31|1|6|0.3|100|piece
Onion|ui|40|1.1|9.3|0.1|80|piece
Mushrooms|champignons|22|3.1|3.3|0.3|100|portion
Green beans, cooked|sperziebonen|35|1.9|7.9|0.3|150|portion
Peas, cooked|doperwten erwten|78|5.2|14.3|0.3|100|portion
Sweetcorn|mais|67|2.3|14.3|1.2|75|portion
Zucchini, cooked|courgette|15|1.1|2.7|0.4|150|portion
Eggplant, cooked|aubergine|35|0.8|8.7|0.2|150|portion
Brussels sprouts, cooked|spruitjes|36|2.5|7.1|0.5|150|portion
Cabbage, cooked|kool|23|1.3|5.5|0.1|150|portion
Leek, cooked|prei|31|0.8|7.6|0.2|120|portion
Beetroot, cooked|bieten rode biet|44|1.7|10|0.2|100|portion
Olives|olijven|145|1|3.8|15.3|25|handful
Potatoes, boiled|aardappelen gekookt|86|1.7|20|0.1|200|portion
Mashed potatoes|aardappelpuree|113|1.9|16.8|4.2|200|portion
French fries|friet patat frites|312|3.4|41.4|14.7|150|portion
Sweet potato, baked|zoete aardappel|90|2|20.7|0.1|180|piece
White rice, cooked|witte rijst|130|2.7|28.2|0.3|180|portion
Brown rice, cooked|zilvervliesrijst bruine rijst|123|2.7|25.6|1|180|portion
Pasta, cooked|pasta spaghetti macaroni penne|158|5.8|30.9|0.9|200|portion
Egg noodles, cooked|mie noedels|138|4.5|25.2|2.1|180|portion
Couscous, cooked|couscous|112|3.8|23.2|0.2|180|portion
Quinoa, cooked|quinoa|120|4.4|21.3|1.9|180|portion
Bulgur, cooked|bulgur|83|3.1|18.6|0.2|180|portion
Oats, dry|havermout|379|13.2|67.7|6.5|40|portion
Granola|granola cruesli|489|13.7|53.9|24.3|45|portion
Corn flakes|cornflakes|357|7.5|84.1|0.4|30|bowl
Whole wheat bread|volkoren brood bruin boterham|252|12.4|42.7|3.5|35|slice
White bread|wit brood boterham|266|8.8|49.4|3.3|30|slice
Rye bread|roggebrood|259|8.5|48.3|3.3|40|slice
Whole wheat pita|pitabrood volkoren|262|9.8|55.9|1.7|64|piece
Croissant|croissant|406|8.2|45.8|21|57|piece
Flour tortilla|wrap tortilla|306|8.2|49.4|8|48|piece
Rusk|beschuit|407|13.5|72.3|7.2|10|piece
Rice cake|rijstwafel|387|8.2|81.5|2.8|9|piece
Pancake|pannenkoek|227|6.4|28.3|9.7|75|piece
Boiled egg|gekookt ei|155|12.6|1.1|10.6|50|piece
Fried egg|gebakken ei spiegelei|196|13.6|0.8|14.8|46|piece
Scrambled eggs|roerei|149|10|1.6|11|120|portion
Chicken breast, cooked|kipfilet kip|165|31|0|3.6|120|portion
Chicken thigh, cooked|kippendij kip|179|24.8|0|8.2|120|portion
Ham, sliced|ham achterham beleg|100|16.9|0.6|3.4|23|slice
Salami|salami|407|22.6|1.6|33.7|10|slice
Ground beef, cooked|rundergehakt gehakt|272|27|0|17.4|100|portion
Ground pork, cooked|varkensgehakt gehakt|289|26.7|0.6|20|100|portion
Beef steak, grilled|biefstuk|175|28.6|0|5.8|120|portion
Pork tenderloin, cooked|varkenshaas varkensvlees|143|26.2|0|3.5|120|portion
Bacon, cooked|spek bacon|548|35.7|1.4|43.3|8|slice
Ground lamb, cooked|lamsgehakt|283|24.8|0|19.6|100|portion
Hot dog sausage|knakworst worst|316|11.2|3.4|28.3|50|piece
Salmon, cooked|zalm|206|22.1|0|12.3|125|portion
Tuna in water|tonijn water|86|19.4|0|1|80|portion
Tuna in oil|tonijn olie|198|29.1|0|8.2|80|portion
Cod, cooked|kabeljauw vis|105|22.8|0|0.9|125|portion
Fish sticks|vissticks|277|11|21.7|16.2|28|piece
Shrimp, cooked|garnalen|119|22.8|1.5|1.7|85|portion
Tofu|tofu tahoe|76|8.1|1.9|4.8|100|portion
Lentils, cooked|linzen|116|9|20.1|0.4|150|portion
Chickpeas, canned|kikkererwten|139|7|22.5|2.8|120|portion
Kidney beans, canned|kidneybonen bonen|124|8|21.5|1.1|120|portion
Black beans, cooked|zwarte bonen|132|8.9|23.7|0.5|120|portion
Hummus|hummus houmous|166|7.9|14.3|9.6|30|portion
Falafel|falafel|333|13.3|31.8|17.8|17|piece
Veggie burger|vegetarische burger vega|177|15.7|14.3|6.3|70|piece
Gouda cheese|kaas goudse|356|24.9|2.2|27.4|20|slice
Edam cheese|kaas edammer|357|25|1.4|27.8|20|slice
Cheddar cheese|kaas cheddar|404|22.9|3.1|33.3|20|slice
Mozzarella|mozzarella kaas|300|22.2|2.2|22.4|60|portion
Feta|feta kaas|264|14.2|4.1|21.3|40|portion
Brie|brie kaas|334|20.8|0.5|27.7|30|portion
Parmesan|parmezaanse kaas|392|35.8|3.2|25.8|10|portion
Cream cheese|roomkaas zuivelspread|350|6.2|5.5|34.4|15|portion
Cottage cheese|huttenkase cottage|81|10.4|4.8|2.3|100|portion
Yogurt, whole milk|volle yoghurt|61|3.5|4.7|3.2|150|bowl
Yogurt, low fat|magere yoghurt halfvolle|63|5.2|7|1.6|150|bowl
Greek yogurt, fat free|griekse yoghurt mager|59|10.2|3.6|0.4|150|bowl
Greek yogurt, whole milk|griekse yoghurt vol|97|9|4|5|150|bowl
Fruit yogurt|vruchtenyoghurt|99|4|18.6|1.1|150|bowl
Heavy cream|slagroom room|340|2.8|2.7|36.1|30|portion
Butter|boter roomboter|717|0.8|0.1|81.1|5|portion
Margarine|margarine|717|0.2|0.7|80.7|5|portion
Olive oil|olijfolie olie|884|0|0|100|10|tablespoon
Sunflower oil|zonnebloemolie olie|884|0|0|100|10|tablespoon
Mayonnaise|mayonaise mayo|680|1|0.6|74.8|15|tablespoon
Ketchup|ketchup|101|1|27.4|0.1|15|tablespoon
Tomato pasta sauce|tomatensaus pastasaus|50|1.4|7.4|1.6|130|portion
Pesto|pesto|418|9.8|10.1|37.6|20|tablespoon
Soy sauce|sojasaus|53|8.1|4.9|0.6|15|tablespoon
Peanut butter|pindakaas|598|22.2|22.3|51.4|15|tablespoon
Chocolate hazelnut spread|chocoladepasta nutella|541|5.4|62.2|29.7|15|tablespoon
Jam|jam|278|0.4|68.9|0.1|15|tablespoon
Honey|honing|304|0.3|82.4|0|15|tablespoon
Sugar|suiker|387|0|100|0|4|teaspoon
Almonds|amandelen noten|579|21.1|21.6|49.9|25|handful
Walnuts|walnoten noten|654|15.2|13.7|65.2|25|handful
Hazelnuts|hazelnoten noten|628|14.9|16.7|60.8|25|handful
Cashews|cashewnoten noten|553|18.2|30.2|43.9|25|handful
Peanuts|pinda's noten|587|24.4|21.3|49.7|25|handful
Chia seeds|chiazaad|486|16.5|42.1|30.7|10|tablespoon
Flaxseed|lijnzaad|534|18.3|28.9|42.2|10|tablespoon
Milk chocolate|melkchocolade|535|7.7|59.4|29.7|20|portion
Dark chocolate|pure chocolade|598|7.8|45.9|42.6|20|portion
Chocolate chip cookie|koekje|492|4.9|68.2|22.6|12|piece
Butter cookie|roomboterkoekje koekje|467|6.1|68.9|18.8|5|piece
Granola bar|mueslireep|471|10.1|64.4|19.8|28|piece
Glazed doughnut|donut|403|6.4|44.3|22.8|60|piece
Chocolate cake|chocoladetaart cake|371|5.3|53.4|15.1|95|slice
Apple pie|appeltaart|265|2.4|37.1|12.5|125|slice
Vanilla ice cream|vanille ijs|207|3.5|23.6|11|66|portion
Potato chips|chips|532|6.4|53.8|34|30|handful
Popcorn, plain|popcorn|387|12.9|77.8|4.5|15|portion
Cheese pizza|pizza kaas margherita|268|10.4|29|12.3|150|portion
Hamburger with bun|hamburger|297|16.5|31.5|12|110|piece
Cheeseburger with bun|cheeseburger|308|16.5|28|14.7|120|piece
Lasagna with meat|lasagne|124|6.6|14.4|4.4|300|portion
Spaghetti with meat sauce|spaghetti bolognese|121|5.8|17.2|3.3|350|portion
Macaroni and cheese|macaroni kaas|164|6.7|23.1|5|250|portion
Burrito with beans and beef|burrito|191|11.5|19.5|7.5|240|piece
Potato salad|aardappelsalade|143|2.7|11.2|8.2|150|portion
Tomato soup|tomatensoep soep|32|0.7|7.5|0.2|250|bowl
Whey protein powder|eiwitpoeder whey|352|78.1|6.2|1.6|30|scoop
"""

    /// The same for drinks, in milliliters.
    private static let drinkTable = """
Whole milk|volle melk|61|3.1|4.8|3.2|200|glass
Semi-skimmed milk|halfvolle melk|50|3.3|4.8|2|200|glass
Skimmed milk|magere melk|34|3.4|5|0.1|200|glass
Buttermilk|karnemelk|40|3.3|4.8|0.9|200|glass
Chocolate milk|chocolademelk chocomel|76|3|12.1|1.9|200|glass
Soy milk|sojamelk sojadrink|54|3.3|6.3|1.8|200|glass
Almond milk, unsweetened|amandelmelk|15|0.6|0.6|1.1|200|glass
Coffee, black|koffie zwart|1|0.1|0|0|150|cup
Tea, black|thee|1|0|0.3|0|200|cup
Cola|cola frisdrank|42|0|10.4|0.2|330|can
Orange juice|sinaasappelsap jus|49|0.7|11.5|0.1|200|glass
Apple juice|appelsap|46|0.1|11.3|0.1|200|glass
Beer|bier pils|43|0.5|3.5|0|250|glass
Wine|wijn|83|0.1|2.7|0|150|glass
Espresso|espresso koffie|9|0.1|1.7|0.2|30|cup
Iced coffee|ijskoffie|60|1.5|11.4|1|250|glass
Hot chocolate|warme chocolademelk|77|3.5|10.7|2.3|200|cup
Iced tea|ijsthee ice tea|36|0|9.1|0|330|can
Diet cola|cola light zero frisdrank|0|0|0.1|0|330|can
Lemon-lime soda|sprite 7up frisdrank|41|0.1|10.4|0|330|can
Orange soda|sinas fanta frisdrank|48|0|12.3|0|330|can
Ginger ale|ginger ale frisdrank|34|0|8.8|0|200|glass
Tonic water|tonic frisdrank|34|0|8.8|0|200|glass
Lemonade|limonade citroen|40|0.1|10.4|0|250|glass
Energy drink|energiedrank red bull|43|0.5|10.2|0|250|can
Energy drink, sugar free|energiedrank suikervrij|5|0.3|0.7|0.1|250|can
Sports drink|sportdrank|32|0|7.8|0.1|500|bottle
Fruit smoothie|smoothie fruit|52|0.4|12.4|0.3|250|glass
Cranberry juice drink|cranberrysap|52|0|12.3|0.3|200|glass
Alcohol-free beer|alcoholvrij bier 0.0|37|0.2|8.1|0.1|330|bottle
Light beer|licht bier|29|0.2|1.6|0|250|glass
Spirits|sterke drank gin rum vodka whisky jenever|231|0|0|0|35|glass
"""
}

extension FoodItem {
    init?(row: Substring, isDrink: Bool) {
        let parts = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 8, let portion = Int(parts[6]) else { return nil }
        let numbers = parts[2...5].compactMap(Double.init)
        guard numbers.count == 4 else { return nil }
        self.init(
            name: parts[0], otherNames: parts[1],
            per100: Nutrition(calories: numbers[0], protein: numbers[1], carbs: numbers[2], fat: numbers[3]),
            portionGrams: portion, portionName: parts[7], isDrink: isDrink
        )
    }
}
