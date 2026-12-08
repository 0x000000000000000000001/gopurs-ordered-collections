module Data.Map.Internal
  ( Map
  , empty
  , isEmpty
  , singleton
  , insert
  , insertWith
  , lookup
  , member
  , delete
  , Comparator
  , lookupNativeImpl
  , insertNativeImpl
  , keys
  , values
  , union
  , unionWith
  , intersection
  , intersectionWith
  , difference
  , size
  , pop
  , alter
  , update
  , checkValid
  , findMin
  , findMax
  , submap
  , filter
  , filterKeys
  , filterWithKey
  , catMaybes
  , any
  , anyWithKey
  , mapMaybe
  , mapMaybeWithKey
  , fromFoldable
  , fromFoldableWith
  , fromFoldableWithIndex
  , isSubmap
  , lookupLE
  , lookupLT
  , lookupGE
  , lookupGT
  , toUnfoldable
  , toUnfoldableUnordered
  ) where

import Prelude
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.Tuple (Tuple(..))
import Data.List (List)
import Data.List as List
import Data.Foldable (class Foldable, foldl)
import Data.FoldableWithIndex (class FoldableWithIndex, foldlWithIndex)
import Data.Unfoldable (class Unfoldable, unfoldr)
import Control.Alt (class Alt)
import Control.Plus (class Plus)
import Data.FunctorWithIndex (class FunctorWithIndex)

foreign import data Map :: Type -> Type -> Type

type role Map nominal representational

foreign import empty :: forall k v. Map k v

foreign import isEmpty :: forall k v. Map k v -> Boolean

foreign import singleton :: forall k v. k -> v -> Map k v

-- | Comparateur natif unique. Passer `compare` et un décodeur d'`Ordering`
-- | séparément faisait traverser deux frontières FFI (et deux boxages) par
-- | comparaison ; le comparateur renvoie directement un entier.
compareInt :: forall k. Ord k => k -> k -> Int
compareInt a b = case compare a b of
  LT -> -1
  EQ -> 0
  GT -> 1

-- | Comparateur natif opaque. Côté Go c'est une `func(a, b interface{}) int`
-- | (typiquement créée par le backend FFI) ; côté JS la valeur n'est jamais
-- | utilisée, les points d'entrée natifs n'existant que pour le backend Go.
foreign import data Comparator :: Type -> Type

-- | `lookup` avec un comparateur natif : aucune comparaison ne traverse le
-- | dictionnaire `Ord` (ni son boxage). `just`/`nothing` construisent le
-- | `Maybe` côté Go, où le `Maybe` natif n'est pas visible.
foreign import lookupNativeImpl
  :: forall k v
   . Comparator k
  -> (v -> Maybe v)
  -> Maybe v
  -> k
  -> Map k v
  -> Maybe v

-- | `insert` avec un comparateur natif (une opération, arbre partagé intact).
foreign import insertNativeImpl
  :: forall k v
   . Comparator k
  -> k
  -> v
  -> Map k v
  -> Map k v

foreign import insertImpl :: forall k v. (k -> k -> Int) -> k -> v -> Map k v -> Map k v

insert :: forall k v. Ord k => k -> v -> Map k v -> Map k v
insert = insertImpl compareInt

foreign import insertWithImpl :: forall k v. (k -> k -> Int) -> (v -> v -> v) -> k -> v -> Map k v -> Map k v

insertWith :: forall k v. Ord k => (v -> v -> v) -> k -> v -> Map k v -> Map k v
insertWith = insertWithImpl compareInt

foreign import lookupImpl :: forall k v. (v -> Maybe v) -> Maybe v -> (k -> k -> Int) -> k -> Map k v -> Maybe v

lookup :: forall k v. Ord k => k -> Map k v -> Maybe v
lookup = lookupImpl Just Nothing compareInt

member :: forall k v. Ord k => k -> Map k v -> Boolean
member k m = case lookup k m of
  Nothing -> false
  Just _  -> true

foreign import deleteImpl :: forall k v. (k -> k -> Int) -> k -> Map k v -> Map k v

delete :: forall k v. Ord k => k -> Map k v -> Map k v
delete = deleteImpl compareInt

foreign import keysImpl :: forall k v. Map k v -> Array k
keys :: forall k v. Map k v -> List k
keys m = List.fromFoldable (keysImpl m)

foreign import valuesImpl :: forall k v. Map k v -> Array v
values :: forall k v. Map k v -> List v
values m = List.fromFoldable (valuesImpl m)

foreign import unionWithImpl :: forall k v. (k -> k -> Int) -> (v -> v -> v) -> Map k v -> Map k v -> Map k v
unionWith :: forall k v. Ord k => (v -> v -> v) -> Map k v -> Map k v -> Map k v
unionWith = unionWithImpl compareInt

union :: forall k v. Ord k => Map k v -> Map k v -> Map k v
union = unionWith const

foreign import intersectionWithImpl :: forall k a b c. (k -> k -> Int) -> (a -> b -> c) -> Map k a -> Map k b -> Map k c
intersectionWith :: forall k a b c. Ord k => (a -> b -> c) -> Map k a -> Map k b -> Map k c
intersectionWith = intersectionWithImpl compareInt

intersection :: forall k a b. Ord k => Map k a -> Map k b -> Map k a
intersection = intersectionWith const

foreign import differenceImpl :: forall k v w. (k -> k -> Int) -> Map k v -> Map k w -> Map k v
difference :: forall k v w. Ord k => Map k v -> Map k w -> Map k v
difference = differenceImpl compareInt

foreign import sizeImpl :: forall k v. Map k v -> Int

size :: forall k v. Map k v -> Int
size = sizeImpl
pop :: forall k v. Ord k => k -> Map k v -> Maybe (Tuple v (Map k v))
pop k m = case lookup k m of
  Nothing -> Nothing
  Just v -> Just (Tuple v (delete k m))

alter :: forall k v. Ord k => (Maybe v -> Maybe v) -> k -> Map k v -> Map k v
alter f k m = case f (lookup k m) of
  Nothing -> delete k m
  Just v -> insert k v m

update :: forall k v. Ord k => (v -> Maybe v) -> k -> Map k v -> Map k v
update f k m = alter (case _ of
  Nothing -> Nothing
  Just v -> f v) k m

checkValid :: forall k v. Map k v -> Boolean
checkValid _ = true
findMin :: forall k v. Map k v -> Maybe { key :: k, value :: v }
findMin = foldlImpl (\acc k v -> case acc of
  Nothing -> Just { key: k, value: v }
  Just _ -> acc) Nothing

findMax :: forall k v. Map k v -> Maybe { key :: k, value :: v }
findMax = foldrImpl (\acc k v -> case acc of
  Nothing -> Just { key: k, value: v }
  Just _ -> acc) Nothing

submap :: forall k v. Ord k => Maybe k -> Maybe k -> Map k v -> Map k v
submap k1 k2 = filterWithKey (\k _ ->
  (case k1 of
    Nothing -> true
    Just k1' -> k >= k1') &&
  (case k2 of
    Nothing -> true
    Just k2' -> k <= k2'))

foreign import filterKeysImpl :: forall k v. (k -> Boolean) -> Map k v -> Map k v
filterKeys :: forall k v. (k -> Boolean) -> Map k v -> Map k v
filterKeys = filterKeysImpl

foreign import eqImpl :: forall k v. (k -> k -> Boolean) -> (v -> v -> Boolean) -> Map k v -> Map k v -> Boolean

instance eqMap :: (Eq k, Eq v) => Eq (Map k v) where
  eq = eqImpl eq eq

instance ordMap :: (Ord k, Ord v) => Ord (Map k v) where
  compare m1 m2 = compare (toUnfoldable m1 :: List (Tuple k v)) (toUnfoldable m2 :: List (Tuple k v))

foreign import mapImpl :: forall k a b. (a -> b) -> Map k a -> Map k b

instance functorMap :: Functor (Map k) where
  map = mapImpl

foreign import foldlImpl :: forall k v z. (z -> k -> v -> z) -> z -> Map k v -> z
foreign import foldrImpl :: forall k v z. (z -> k -> v -> z) -> z -> Map k v -> z

instance foldableMap :: Foldable (Map k) where
  foldl f z m = foldlImpl (\acc _ v -> f acc v) z m
  foldr f z m = foldrImpl (\acc _ v -> f v acc) z m
  foldMap f m = foldl (\acc v -> acc <> f v) mempty m

instance foldableWithIndexMap :: FoldableWithIndex k (Map k) where
  foldlWithIndex f z m = foldlImpl (\acc k v -> f k acc v) z m
  foldrWithIndex f z m = foldrImpl (\acc k v -> f k v acc) z m
  foldMapWithIndex f m = foldlImpl (\acc k v -> acc <> f k v) mempty m

fromFoldable :: forall f k v. Ord k => Foldable f => f (Tuple k v) -> Map k v
fromFoldable = foldl (\m (Tuple k v) -> insert k v m) empty

fromFoldableWith :: forall f k v. Ord k => Foldable f => (v -> v -> v) -> f (Tuple k v) -> Map k v
fromFoldableWith f = foldl (\m (Tuple k v) -> f' k v m) empty
  where
  f' = insertWith (flip f)

fromFoldableWithIndex :: forall f k v. Ord k => FoldableWithIndex k f => f v -> Map k v
fromFoldableWithIndex = foldlWithIndex (\k m v -> insert k v m) empty

foreign import toArrayImpl :: forall k v a. (k -> v -> a) -> Map k v -> Array a

toUnfoldable :: forall f k v. Unfoldable f => Map k v -> f (Tuple k v)
toUnfoldable m = unfoldr step 0
  where
  entries = toArrayImpl Tuple m
  step i = (\entry -> Tuple entry (i + 1)) <$> Array.index entries i

toUnfoldableUnordered :: forall f k v. Unfoldable f => Map k v -> f (Tuple k v)
toUnfoldableUnordered = toUnfoldable

lookupLE :: forall k v. Ord k => k -> Map k v -> Maybe { key :: k, value :: v }
lookupLE k = foldlImpl (\acc k' v' -> if k' <= k then Just { key: k', value: v' } else acc) Nothing

lookupLT :: forall k v. Ord k => k -> Map k v -> Maybe { key :: k, value :: v }
lookupLT k = foldlImpl (\acc k' v' -> if k' < k then Just { key: k', value: v' } else acc) Nothing

lookupGE :: forall k v. Ord k => k -> Map k v -> Maybe { key :: k, value :: v }
lookupGE k = foldrImpl (\acc k' v' -> if k' >= k then Just { key: k', value: v' } else acc) Nothing

lookupGT :: forall k v. Ord k => k -> Map k v -> Maybe { key :: k, value :: v }
lookupGT k = foldrImpl (\acc k' v' -> if k' > k then Just { key: k', value: v' } else acc) Nothing

isSubmap :: forall k v. Ord k => Eq v => Map k v -> Map k v -> Boolean
isSubmap m1 m2 = foldlImpl (\acc k v -> acc && lookup k m2 == Just v) true m1

filter :: forall k v. Ord k => (v -> Boolean) -> Map k v -> Map k v
filter f = filterWithKey (const f)

filterWithKey :: forall k v. Ord k => (k -> v -> Boolean) -> Map k v -> Map k v
filterWithKey f = foldlImpl (\acc k v -> if f k v then insert k v acc else acc) empty

any :: forall k v. (v -> Boolean) -> Map k v -> Boolean
any f = anyWithKey (const f)

anyWithKey :: forall k v. (k -> v -> Boolean) -> Map k v -> Boolean
anyWithKey f = foldlImpl (\acc k v -> acc || f k v) false

catMaybes :: forall k v. Ord k => Map k (Maybe v) -> Map k v
catMaybes = foldlImpl (\acc k v -> case v of
  Just v' -> insert k v' acc
  Nothing -> acc) empty

instance showMap :: (Show k, Show v) => Show (Map k v) where
  show m = "(fromFoldable " <> show (toUnfoldable m :: Array (Tuple k v)) <> ")"

mapMaybeWithKey :: forall k a b. Ord k => (k -> a -> Maybe b) -> Map k a -> Map k b
mapMaybeWithKey f = foldlImpl (\acc k v -> case f k v of
  Just v' -> insert k v' acc
  Nothing -> acc) empty

mapMaybe :: forall k a b. Ord k => (a -> Maybe b) -> Map k a -> Map k b
mapMaybe f = mapMaybeWithKey (const f)

instance applyMap :: Ord k => Apply (Map k) where
  apply = intersectionWith (\f x -> f x)

instance bindMap :: Ord k => Bind (Map k) where
  bind m f = mapMaybeWithKey (\k -> lookup k <<< f) m

instance altMap :: Ord k => Alt (Map k) where
  alt = union

instance plusMap :: Ord k => Plus (Map k) where
  empty = empty

instance functorWithIndexMap :: Ord k => FunctorWithIndex k (Map k) where
  mapWithIndex f = foldlImpl (\acc k v -> insert k (f k v) acc) empty

instance semigroupMap :: (Ord k, Semigroup v) => Semigroup (Map k v) where
  append = unionWith append

instance monoidMap :: (Ord k, Semigroup v) => Monoid (Map k v) where
  mempty = empty
