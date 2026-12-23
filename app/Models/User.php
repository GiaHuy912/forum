<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Support\Facades\DB;

#[Fillable(['name', 'email', 'password', 'role_id', 'reputation'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasFactory, Notifiable;

    /**
     * Get the posts written by the user.
     */
    public function posts()
    {
        return $this->hasMany(Post::class);
    }

    /**
     * Get the comments written by the user.
     */
    public function comments()
    {
        return $this->hasMany(Comment::class);
    }

    public function getRoleAttribute(?string $value): string
    {
        if ($value !== null) {
            return $value;
        }

        if (isset($this->attributes['role_id']) && $this->attributes['role_id'] !== null) {
            return (string) (DB::table('roles')->where('id', $this->attributes['role_id'])->value('name') ?? 'member');
        }

        return 'member';
    }

    public function isAdmin(): bool
    {
        if ($this->getConnection()->getDriverName() === 'sqlsrv') {
            return (bool) $this->is_active && $this->getConnection()->table('roles')
                ->where('id', $this->role_id)->where('name', 'admin')->exists();
        }

        return $this->role === 'admin';
    }

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
        ];
    }
}
