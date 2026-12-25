module IngredientTest exposing (all)

import Expect
import Page.Recipe.Ingredient as Ingredient
import Test exposing (Test, describe, test)


all : Test
all =
    describe "Ingredient.scale"
        [ doubles "every way to write a number"
            [ ( "1 kg mjöl", "2 kg mjöl" )
            , ( "250g fläskfärs", "500g fläskfärs" )
            , ( "1,25 tsk salt", "2,5 tsk salt" )
            , ( "0.75 kg sura äpplen", "1,5 kg sura äpplen" )
            , ( "1/3 dl mjölk", "0,67 dl mjölk" )
            , ( "2 3/4 dl socker", "5,5 dl socker" )
            , ( "½ tsk flingsalt", "1 tsk flingsalt" )
            , ( "1 ½ dl vetemjöl", "3 dl vetemjöl" )
            , ( "2¼ dl vatten", "4,5 dl vatten" )
            ]
        , doubles "amounts after the name"
            [ ( "ca 7 dl havregryn", "ca 14 dl havregryn" )
            , ( "Pasta 400 g", "Pasta 800 g" )
            , ( "Vitt vin (torrt) 1 dl", "Vitt vin (torrt) 2 dl" )
            , ( "Sås: 2 dl grädde", "Sås: 4 dl grädde" )
            , ( "(2 dl naturell yoghurt)", "(4 dl naturell yoghurt)" )
            ]
        , doubles "amounts that belong together"
            [ ( "1-2 msk soja", "2-4 msk soja" )
            , ( "Kalvfond, 1½–2 dl", "Kalvfond, 3–4 dl" )
            , ( "2 7/8 - 3 3/4 dl cashewnötter", "5,75 - 7,5 dl cashewnötter" )
            , ( "75 g + 2 msk + 1 msk smör", "150 g + 4 msk + 2 msk smör" )
            , ( "4 dl ris, 7,5 dl vatten", "8 dl ris, 15 dl vatten" )
            , ( "170 g eller 12 st digestivekex", "340 g eller 24 st digestivekex" )
            , ( "3 stora/ 6 små äpplen", "6 stora/ 12 små äpplen" )
            ]
        , doubles "only the amounts"
            [ ( "350 g mörk choklad (55%)", "700 g mörk choklad (55%)" )
            , ( "1 dl lagrad ost, 17 %", "2 dl lagrad ost, 17 %" )
            , ( "1 x 25g pack coriander", "2 x 25g pack coriander" )
            , ( "200 g pasta (50 g per person)", "400 g pasta (50 g per person)" )
            , ( "2 kokta humrar à 350 - 400 g", "4 kokta humrar à 350 - 400 g" )
            , ( "4 skivor – ta fram 30 min innan", "8 skivor – ta fram 30 min innan" )
            ]
        , doubles "nothing that doesn't depend on the portions" <|
            List.map (\line -> ( line, line ))
                [ "salt"
                , "Per skål: 1 msk tahini + 1 msk chiliolja"
                , "50 g bröd per person"
                , "en hel kyckling, à 1,4 kg"
                , "ättika (24%)"
                , "15 % grädde"
                , "50/50 högrev- och fläskfärs"
                ]
        , test "shows the line as it's written when the portions aren't changed" <|
            \_ -> Ingredient.scale 1 "1/2 tsk salt" |> Expect.equal "1/2 tsk salt"
        ]


doubles : String -> List ( String, String ) -> Test
doubles description lines =
    test ("doubles " ++ description) <|
        \_ -> List.map (Tuple.first >> Ingredient.scale 2) lines |> Expect.equal (List.map Tuple.second lines)
