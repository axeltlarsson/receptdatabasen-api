module Recipe.IngredientsParser exposing (parseIngredients)

{-| The `IngredientsParser` module provides functionality for extracting
ingredients from a raw Markdown string. It parses the Markdown content,
identifies list items (both ordered and unordered), and returns them as
a list of strings.

This is particularly useful for scenarios where ingredients are stored
as Markdown but need to be processed programmatically for further use.


# Example Usage

    parseIngredients """
    ## Ingredienser
    - 1 kg mjöl
    - 1/2 dl vatten
    ## Tillbehör
    - tomat
    - gurka
    """
    --> [ "1 kg mjöl", "1/2 dl vatten", "tomat", "gurka" ]

-}

import Markdown.Block as Block exposing (Block, extractInlineText)
import Markdown.Parser


{-| Parse a raw Markdown string to extract list items as a list of strings.
-}
parseIngredients : String -> List String
parseIngredients =
    Markdown.Parser.parse >> Result.withDefault [] >> Block.foldl (\block items -> items ++ listItems block) []


listItems : Block -> List String
listItems block =
    let
        inlines child =
            case child of
                Block.Paragraph content ->
                    content

                _ ->
                    []

        itemText =
            List.concatMap inlines >> extractInlineText
    in
    case block of
        Block.UnorderedList _ items ->
            List.map (\(Block.ListItem _ children) -> itemText children) items

        Block.OrderedList _ _ items ->
            List.map itemText items

        _ ->
            []
