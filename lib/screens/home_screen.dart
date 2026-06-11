import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'favorites_screen.dart';
import '../api_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {

  final String baseUrl = 'https://api.themoviedb.org/3';
  late Future<List<Movie>> _moviesFuture;

  @override
  void initState() {
    super.initState();
    _moviesFuture = fetchMovies();
  }

  Future<List<Movie>> fetchMovies() async {
    final response = await http.get(
      Uri.parse('$baseUrl/movie/popular?api_key=$tmdbApiKey&language=ar'),
    );
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final List results = data['results'];
      return results.map((json) => Movie.fromJson(json)).toList();
    } else {
      throw Exception('فشل تحميل الأفلام');
    }
  }

  // التحقق من وجود الفيلم في المفضلة (Firestore)
  Future<bool> isFavorite(int movieId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('favorites')
        .doc(movieId.toString())
        .get();
    return doc.exists;
  }

  // إضافة أو حذف من المفضلة
  Future<void> toggleFavorite(Movie movie) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final favDoc = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('favorites')
        .doc(movie.id.toString());

    final exists = (await favDoc.get()).exists;
    if (exists) {
      await favDoc.delete();
    } else {
      await favDoc.set({
        'id': movie.id,
        'title': movie.title,
        'posterPath': movie.posterPath,
        'overview': movie.overview,
      });
    }
    setState(() {});
  }
  Future<String> _getSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('user_email') ?? 'لا يوجد';  // قيمة افتراضية
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('الأفلام الشائعة'),
            FutureBuilder<String>(
              future: _getSavedEmail(),
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  return Text(
                    'مرحباً، ${snapshot.data}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const FaIcon(FontAwesomeIcons.heart),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FavoritesScreen()),
              );
            },
          ),
          IconButton(
            icon: const FaIcon(FontAwesomeIcons.signOutAlt),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: FutureBuilder<List<Movie>>(
        future: _moviesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          } else if (snapshot.hasError) {
            return Center(child: Text('خطأ: ${snapshot.error}'));
          } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('لا توجد أفلام'));
          }
          final movies = snapshot.data!;
          return ListView.builder(
            itemCount: movies.length,
            itemBuilder: (context, index) {
              final movie = movies[index];
              return _MovieItem(
                movie: movie,
                onFavoriteToggle: () => toggleFavorite(movie),
                isFavoriteFuture: isFavorite(movie.id),
              );
            },
          );
        },
      ),
    );
  }
}

// نموذج الفيلم
class Movie {
  final int id;
  final String title;
  final String? posterPath;
  final String overview;

  Movie({
    required this.id,
    required this.title,
    this.posterPath,
    required this.overview,
  });

  factory Movie.fromJson(Map<String, dynamic> json) {
    return Movie(
      id: json['id'],
      title: json['title'] ?? 'بدون عنوان',
      posterPath: json['poster_path'],
      overview: json['overview'] ?? '',
    );
  }

  String get posterUrl =>
      posterPath != null
          ? 'https://image.tmdb.org/t/p/w200$posterPath'
          : 'https://via.placeholder.com/200x300?text=No+Image';
}

// عرض عنصر الفيلم مع أيقونة المفضلة
class _MovieItem extends StatelessWidget {
  final Movie movie;
  final VoidCallback onFavoriteToggle;
  final Future<bool> isFavoriteFuture;

  const _MovieItem({
    required this.movie,
    required this.onFavoriteToggle,
    required this.isFavoriteFuture,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            movie.posterUrl,
            width: 50,
            height: 75,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.movie),
          ),
        ),
        title: Text(movie.title, maxLines: 2),
        subtitle: Text(movie.overview, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: FutureBuilder<bool>(
          future: isFavoriteFuture,
          builder: (context, snapshot) {
            final isFav = snapshot.data ?? false;
            return IconButton(
              icon: FaIcon(
                isFav ? FontAwesomeIcons.solidHeart : FontAwesomeIcons.heart,
              ),
              color: isFav ? Colors.red : Colors.grey,
              onPressed: onFavoriteToggle,
            );
          },
        ),
      ),
    );
  }
}