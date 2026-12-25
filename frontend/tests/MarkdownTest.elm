module MarkdownTest exposing (all)

import Expect
import Page.Recipe.Markdown exposing (linesToList, renderWithMapping, stepsToList)
import Recipe.IngredientsParser exposing (parseIngredients)
import Test exposing (..)


all : Test
all =
    describe "Plain text as a list"
        [ test "has an item for each line, and headings of lines that end with a colon" <|
            \_ ->
                "Deg:\n5 dl mjölk\n1.5 dl socker\n\nFyllning:\n100 g smör"
                    |> linesToList
                    |> Expect.equal "## Deg\n- 5 dl mjölk\n- 1.5 dl socker\n\n## Fyllning\n- 100 g smör"
        , test "leaves lists and headings alone" <|
            \_ ->
                "## Deg\n- 5 dl mjölk\n* 2 ägg\n\n## Fyllning\n+ 100 g smör"
                    |> (\text -> Expect.equal text (linesToList text))
        , test "takes other kinds of dashes, as when it's pasted" <|
            \_ ->
                linesToList "• 2 dl mjölk\n– 1 ägg\n-1 krm salt"
                    |> Expect.equal "- 2 dl mjölk\n- 1 ägg\n- 1 krm salt"
        , test "can be read without blank lines too" <|
            \_ ->
                "Deg:\n5 dl mjölk\nFyllning:\n100 g smör"
                    |> linesToList
                    |> parseIngredients
                    |> Expect.equal [ "5 dl mjölk", "100 g smör" ]
        , test "is only for steps that have no list already" <|
            \_ ->
                [ "Riv kavringen.\nSätt ugnen på 200 grader.", "1. Koka upp.\n2. Sila.\n\nFrån [ICA](https://www.ica.se)" ]
                    |> List.map stepsToList
                    |> Expect.equal [ "- Riv kavringen.\n- Sätt ugnen på 200 grader.", "1. Koka upp.\n2. Sila.\n\nFrån [ICA](https://www.ica.se)" ]
        , test "has no indentation, which would hide the text" <|
            \_ ->
                stepsToList "* Blanda allt:\n\t* 1 chili\n    * 2 msk soja"
                    |> Expect.equal "* Blanda allt:\n* 1 chili\n* 2 msk soja"
        , test "is shown once" <|
            \_ ->
                renderWithMapping "- 1 ägg\n- 2 dl mjölk" identity (\_ _ -> ())
                    |> Result.map List.length
                    |> Expect.equal (Ok 1)
        ]
