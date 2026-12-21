// The game's animation compression, for the dev tools: decodes a clip's block and encodes ours, with the ACL library the
// game uses (2.1.0). Headers only; build with
//   g++ -std=c++17 -O2 -I <acl>/includes -I <rtm>/includes acl_tool.cpp -o acl_tool
//
//   acl_tool decode <block> <pose>   pose = header, the values of every track at every key, what each track left out
//   acl_tool encode <pose> <block>   pose = header, each track's parent, each track's rest, the values (see clip.py)
// header = uint32 tracks, uint32 keys, float rate. values = rotation x y z w, translation x y z, scale x y z.
#include <acl/compression/compress.h>
#include <acl/compression/track_array.h>
#include <acl/compression/transform_error_metrics.h>
#include <acl/core/ansi_allocator.h>
#include <acl/core/compressed_tracks.h>
#include <acl/decompression/decompress.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static const int VALUES = 10;

static void fail(const char* why) { std::fprintf(stderr, "acl_tool: %s\n", why); std::exit(1); }

static std::vector<uint8_t> read_all(const char* path)
{
    FILE* file = std::fopen(path, "rb");
    if (!file) fail("cannot read the input");
    std::vector<uint8_t> data;
    uint8_t chunk[65536];
    for (size_t n; (n = std::fread(chunk, 1, sizeof chunk, file)) > 0;) data.insert(data.end(), chunk, chunk + n);
    std::fclose(file);
    return data;
}

static void write_all(FILE* file, const void* data, size_t size)
{
    if (std::fwrite(data, 1, size, file) != size) fail("cannot write the output");
}

// Keeps the values, and marks which parts of a track the block left out (bit 1 rotation, 2 translation, 4 scale).
struct Pose : public acl::track_writer
{
    float* values = nullptr;
    mutable std::vector<uint8_t> left_out;

    static constexpr acl::default_sub_track_mode get_default_rotation_mode() { return acl::default_sub_track_mode::variable; }
    static constexpr acl::default_sub_track_mode get_default_translation_mode() { return acl::default_sub_track_mode::variable; }
    static constexpr acl::default_sub_track_mode get_default_scale_mode() { return acl::default_sub_track_mode::variable; }
    rtm::quatf RTM_SIMD_CALL get_variable_default_rotation(uint32_t track) const { left_out[track] |= 1; return rtm::quat_identity(); }
    rtm::vector4f RTM_SIMD_CALL get_variable_default_translation(uint32_t track) const { left_out[track] |= 2; return rtm::vector_zero(); }
    rtm::vector4f RTM_SIMD_CALL get_variable_default_scale(uint32_t track) const { left_out[track] |= 4; return rtm::vector_set(1.0F); }

    void RTM_SIMD_CALL write_rotation(uint32_t track, rtm::quatf_arg0 value) { rtm::quat_store(value, values + track * VALUES); }
    void RTM_SIMD_CALL write_translation(uint32_t track, rtm::vector4f_arg0 value) { rtm::vector_store3(value, values + track * VALUES + 4); }
    void RTM_SIMD_CALL write_scale(uint32_t track, rtm::vector4f_arg0 value) { rtm::vector_store3(value, values + track * VALUES + 7); }
};

static acl::compressed_tracks* aligned_block(const std::vector<uint8_t>& data)
{
    void* memory = std::aligned_alloc(16, (data.size() + 15) / 16 * 16);
    std::memcpy(memory, data.data(), data.size());
    acl::error_result error;
    acl::compressed_tracks* block = acl::make_compressed_tracks(memory, &error);
    if (!block || error.any()) fail(error.c_str());
    if (block->is_valid(true).any()) fail("the block fails its check");
    if (block->get_size() != data.size()) fail("the block's size does not match the data");
    return block;
}

static void decode(const char* in, const char* out)
{
    const acl::compressed_tracks* block = aligned_block(read_all(in));
    const uint32_t tracks = block->get_num_tracks(), keys = block->get_num_samples_per_track();
    const float rate = block->get_sample_rate();
    std::fprintf(stderr, "version %u, type %u, %u tracks, %u keys, %.1f a second, %u bytes\n",
        unsigned(block->get_version()), unsigned(block->get_track_type()), tracks, keys, rate, block->get_size());

    acl::decompression_context<acl::default_transform_decompression_settings> context;
    if (!context.initialize(*block)) fail("cannot start decoding");
    std::vector<float> values(size_t(tracks) * keys * VALUES);
    Pose pose;
    pose.left_out.assign(tracks, 0);
    for (uint32_t key = 0; key < keys; ++key)
    {
        pose.values = values.data() + size_t(key) * tracks * VALUES;
        context.seek(float(key) / rate, acl::sample_rounding_policy::nearest);
        context.decompress_tracks(pose);
    }

    FILE* file = std::fopen(out, "wb");
    if (!file) fail("cannot open the output");
    write_all(file, &tracks, 4);
    write_all(file, &keys, 4);
    write_all(file, &rate, 4);
    write_all(file, values.data(), values.size() * sizeof(float));
    write_all(file, pose.left_out.data(), pose.left_out.size());
    std::fclose(file);
}

static void encode(const char* in, const char* out)
{
    const std::vector<uint8_t> data = read_all(in);
    uint32_t tracks, keys;
    float rate;
    std::memcpy(&tracks, &data[0], 4);
    std::memcpy(&keys, &data[4], 4);
    std::memcpy(&rate, &data[8], 4);
    const size_t rest_at = 12 + size_t(tracks) * 4, values_at = rest_at + size_t(tracks) * VALUES * 4;
    if (data.size() != values_at + size_t(tracks) * keys * VALUES * 4) fail("the pose file has the wrong size");
    std::vector<int32_t> parents(tracks);
    std::memcpy(parents.data(), &data[12], size_t(tracks) * 4);
    std::vector<float> rest(size_t(tracks) * VALUES), values(size_t(tracks) * keys * VALUES);
    std::memcpy(rest.data(), &data[rest_at], rest.size() * sizeof(float));
    std::memcpy(values.data(), &data[values_at], values.size() * sizeof(float));
    const auto transform = [](const float* v) {
        return rtm::qvv_set(rtm::quat_normalize(rtm::quat_load(v)), rtm::vector_load3(v + 4), rtm::vector_load3(v + 7));
    };

    acl::ansi_allocator allocator;
    acl::track_array_qvvf list(allocator, tracks);
    for (uint32_t i = 0; i < tracks; ++i)
    {
        acl::track_desc_transformf description;
        description.output_index = i;
        description.parent_index = parents[i] < 0 ? acl::k_invalid_track_index : uint32_t(parents[i]);
        // A part that only ever equals its default is left out, and the game keeps what the character's own rest pose
        // has there. So the default is the bone's rest, as in the game's clips.
        description.default_value = transform(&rest[size_t(i) * VALUES]);
        acl::track_qvvf track = acl::track_qvvf::make_reserve(description, allocator, keys, rate);
        for (uint32_t key = 0; key < keys; ++key)
            track[key] = transform(&values[(size_t(key) * tracks + i) * VALUES]);
        list[i] = std::move(track);
    }

    acl::qvvf_transform_error_metric metric;
    acl::compression_settings settings = acl::get_default_compression_settings();
    settings.error_metric = &metric;
    acl::compressed_tracks* block = nullptr;
    acl::output_stats stats;
    const acl::error_result error = acl::compress_track_list(allocator, list, settings, block, stats);
    if (error.any()) fail(error.c_str());
    if (block->is_valid(true).any()) fail("the new block fails its check");

    FILE* file = std::fopen(out, "wb");
    if (!file) fail("cannot open the output");
    write_all(file, block, block->get_size());
    std::fclose(file);
    std::fprintf(stderr, "%u tracks, %u keys: %u bytes\n", tracks, keys, block->get_size());
    allocator.deallocate(block, block->get_size());
}

int main(int argc, char** argv)
{
    if (argc == 4 && !std::strcmp(argv[1], "decode")) decode(argv[2], argv[3]);
    else if (argc == 4 && !std::strcmp(argv[1], "encode")) encode(argv[2], argv[3]);
    else fail("usage: acl_tool decode|encode <in> <out>");
}
